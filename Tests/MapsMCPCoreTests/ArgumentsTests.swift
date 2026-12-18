import Foundation
import Testing

@testable import MapsMCPCore

@Suite("Arguments")
struct ArgumentsTests {

    private static let region: Value = [
        "center": ["latitude": 1, "longitude": 1], "span": ["latitudeDelta": 1, "longitudeDelta": 1],
    ]

    private static func camera(_ changes: [String: Value] = [:]) -> Value {
        var fields: [String: Value] = [
            "centerCoordinate": ["latitude": 48.8584, "longitude": 2.2945], "centerCoordinateDistance": 500,
        ]
        fields.merge(changes) { $1 }
        return .object(fields)
    }

    @Test("A camera MapKit would reject is refused before the service is called")
    func invalidCameras() async {
        let service = FakeMapService()
        let invalid: [Value] = [
            Self.camera(["pitch": 91]), Self.camera(["pitch": -1]), Self.camera(["heading": 361]),
            Self.camera(["centerCoordinateDistance": 0]),
            Self.camera(["centerCoordinateDistance": .double(Configuration.cameraDistanceRange.upperBound + 1)]),
            Self.camera(["centerCoordinate": ["latitude": 0]]), Self.camera(["zoom": 3]),
            ["centerCoordinateDistance": 500],
        ]
        for camera in invalid {
            let result = await call(ToolCatalog.snapshotMapName, ["camera": camera], service: service)
            #expect(result.isError, "\(camera)")
        }
        #expect(service.calls.isEmpty)
    }

    @Test("A camera at the edge of its ranges is accepted and a missing pitch and heading are 0")
    func cameraEdges() async throws {
        let service = FakeMapService()
        let edge = await call(
            ToolCatalog.snapshotMapName,
            ["camera": Self.camera(["pitch": 90, "heading": 360, "centerCoordinateDistance": 1])], service: service)
        #expect(!edge.isError, "\(edge.text)")
        let bare = await call(ToolCatalog.snapshotMapName, ["camera": Self.camera()], service: service)
        #expect(!bare.isError)
        let request = try #require(service.requests.last as? MapSnapshotRequest)
        guard case .camera(let camera) = request.view else {
            Issue.record("not a camera")
            return
        }
        #expect(camera.pitch == 0 && camera.heading == 0)
    }

    @Test("A radius below the minimum is moved up and reported")
    func radiusMinimum() async throws {
        let service = FakeMapService()
        service.places = Fixtures.places(1)
        let result = await call(
            ToolCatalog.searchPointsOfInterestName,
            ["center": ["latitude": 48.85, "longitude": 2.29], "radius": 0.2], service: service)
        #expect(result.notices.hasPrefix("radius=0.2 is outside"))
        guard case .circle(_, let radius)? = (service.requests.first as? PointsOfInterestRequest)?.area else {
            Issue.record("not a circle")
            return
        }
        #expect(radius == Configuration.radiusRange.lowerBound)
        let text = await call(
            ToolCatalog.searchPointsOfInterestName,
            ["center": ["latitude": 48.85, "longitude": 2.29], "radius": "far"], service: service)
        #expect(text.isError && text.text.contains("a number of metres was expected"))
    }

    @Test("An offset past its range is moved and a wrong type is refused")
    func offsetAndTypes() async {
        let service = FakeMapService()
        service.places = Fixtures.places(2)
        let past = await call(
            ToolCatalog.searchName,
            ["naturalLanguageQuery": "x", "offset": .int(Configuration.offsetRange.upperBound + 1)], service: service)
        #expect(
            past.notices.hasPrefix(
                "offset=\(Configuration.offsetRange.upperBound + 1) is outside 0–\(Configuration.offsetRange.upperBound); \(Configuration.offsetRange.upperBound) was used."
            ))
        let negative = await call(ToolCatalog.searchName, ["naturalLanguageQuery": "x", "offset": -1], service: service)
        #expect(negative.notices.hasPrefix("offset=-1 is outside 0–"))
        let fraction = await call(ToolCatalog.searchName, ["naturalLanguageQuery": "x", "limit": 1.5], service: service)
        #expect(fraction.isError && fraction.text.contains("a whole number was expected"))
        let number = await call(ToolCatalog.searchName, ["naturalLanguageQuery": 5], service: service)
        #expect(number.isError && number.text.contains("text was expected"))
        let flag = await call(
            ToolCatalog.openInMapsName, ["mapItems": [Fixtures.place], "showsTraffic": "yes"], service: service)
        #expect(flag.isError && flag.text.contains("true or false was expected"))
    }

    @Test("Opening Maps takes mapCenter with mapSpan or a camera, never both and never half")
    func launchViews() async throws {
        let service = FakeMapService()
        let camera = await call(
            ToolCatalog.openInMapsName, ["mapItems": [Fixtures.place], "camera": Self.camera()], service: service)
        #expect(!camera.isError, "\(camera.text)")
        let request = try #require(service.requests.last as? OpenMapsRequest)
        guard case .camera? = request.view else {
            Issue.record("not a camera")
            return
        }
        let span: Value = ["latitudeDelta": 0.1, "longitudeDelta": 0.1]
        let calls = service.calls.count
        for arguments: [String: Value] in [
            ["mapItems": [Fixtures.place], "mapSpan": span],
            ["mapItems": [Fixtures.place], "mapCenter": ["latitude": 1, "longitude": 1], "camera": Self.camera()],
            [
                "mapItems": [Fixtures.place], "mapCenter": ["latitude": 1, "longitude": 1], "mapSpan": span,
                "camera": Self.camera(),
            ],
            ["mapItems": [Fixtures.place], "directionsMode": "flying"],
            ["mapItems": [Fixtures.place], "mapType": "terrain"],
            ["mapItems": [Fixtures.place, ["identifier": "I1", "location": ["latitude": 1, "longitude": 1]]]],
        ] {
            let result = await call(ToolCatalog.openInMapsName, arguments, service: service)
            #expect(result.isError, "\(arguments)")
        }
        #expect(service.calls.count == calls)
    }

    @Test("Travel time takes no alternate routes, and completion's required region priority needs a region")
    func argumentsOfOneTool() async {
        let alternates = await call(
            ToolCatalog.getTravelTimeName, Fixtures.trip.merging(["requestsAlternateRoutes": true]) { $1 })
        #expect(alternates.isError)
        #expect(alternates.text.contains("is not an argument of maps_get_travel_time"))
        let completion = await call(
            ToolCatalog.completeSearchName, ["queryFragment": "x", "regionPriority": "required"])
        #expect(completion.isError && completion.text.contains("pass region"))
    }

    @Test("Every transport type of directions and none else is accepted")
    func transportTypes() async {
        for type in MapKitNames.routeTransportTypes.map(\.name) {
            let service = FakeMapService()
            service.routeRecords = [Fixtures.route(steps: 1, points: 2)]
            let result = await call(
                ToolCatalog.getDirectionsName, Fixtures.trip.merging(["transportType": .string(type)]) { $1 },
                service: service)
            #expect(!result.isError, "\(type)")
            #expect((service.requests.first as? DirectionsRequest)?.transportType == type)
        }
        let flying = await call(
            ToolCatalog.getTravelTimeName, Fixtures.trip.merging(["transportType": "flying"]) { $1 })
        #expect(flying.isError && flying.text.contains("transit"))
    }

    @Test("Directions and the geometry of a route share one kept calculation")
    func routesAreKept() async {
        let service = FakeMapService()
        service.routeRecords = [Fixtures.route(steps: 2, points: 4)]
        let tools = MapTools(service: service, calendar: Fixtures.calendar)
        _ = await call(tools, ToolCatalog.getDirectionsName, Fixtures.trip)
        _ = await call(tools, ToolCatalog.getRoutePolylineName, Fixtures.trip.merging(["limit": 2]) { $1 })
        #expect(service.calls == ["routes"])
        _ = await call(
            tools, ToolCatalog.getRoutePolylineName, Fixtures.trip.merging(["transportType": "cycling"]) { $1 })
        #expect(service.calls == ["routes", "routes"])
    }

    @Test("A search with a different filter is a different kept request, and the oldest is dropped past the capacity")
    func keptResponses() async {
        let service = FakeMapService()
        service.places = Fixtures.places(1)
        let tools = MapTools(service: service, calendar: Fixtures.calendar)
        for index in 0...Configuration.keptResponses {
            _ = await call(tools, ToolCatalog.searchName, ["naturalLanguageQuery": .string("query \(index)")])
        }
        #expect(service.calls.count == Configuration.keptResponses + 1)
        _ = await call(tools, ToolCatalog.searchName, ["naturalLanguageQuery": "query 1"])
        #expect(service.calls.count == Configuration.keptResponses + 1)
        _ = await call(tools, ToolCatalog.searchName, ["naturalLanguageQuery": "query 0"])
        #expect(service.calls.count == Configuration.keptResponses + 2)
        _ = await call(
            tools, ToolCatalog.searchName,
            ["naturalLanguageQuery": "query 1", "pointOfInterestFilter": ["including": ["cafe"]]])
        #expect(service.calls.count == Configuration.keptResponses + 3)
    }

    @Test("A map item that does not resolve says that identifiers change")
    func mapItemNotFound() async {
        let service = FakeMapService()
        service.failure = ToolError.mapItemNotFound
        let result = await call(ToolCatalog.getMapItemName, ["identifier": "gone"], service: service)
        #expect(result.isError && result.text.contains("Search again with maps_search"))
    }

    @Test("A Look Around request passes its filter and its size")
    func lookAroundArguments() async throws {
        let service = FakeMapService()
        let result = await call(
            ToolCatalog.snapshotLookAroundName,
            [
                "coordinate": ["latitude": 48.8584, "longitude": 2.2945], "size": ["width": 300],
                "pointOfInterestFilter": ["excluding": ["cafe"]],
            ], service: service)
        #expect(!result.isError, "\(result.text)")
        let request = try #require(service.requests.first as? LookAroundRequest)
        #expect(request.size == ImageSize(width: 300, height: Configuration.defaultImageHeight))
        #expect(request.pointOfInterestFilter == .excluding(["cafe"]))
    }
}

@Suite("Dates")
struct DateParsingTests {

    private let calendar = Fixtures.calendar

    @Test("The three forms read as the documentation says")
    func forms() throws {
        let offset = try DateParsing.parse("2026-08-12T09:00:00+02:00", argument: "d", calendar: calendar)
        let local = try DateParsing.parse("2026-08-12T09:00", argument: "d", calendar: calendar)
        let day = try DateParsing.parse("2026-08-12", argument: "d", calendar: calendar)
        let zulu = try DateParsing.parse("2026-08-12T07:00:00Z", argument: "d", calendar: calendar)
        #expect(offset == local)
        #expect(offset == zulu)
        #expect(day == calendar.startOfDay(for: local))
        #expect(day < local)
    }

    @Test("A day that does not exist, or a clock time the clocks skip, is refused and not moved")
    func nonexistent() {
        for text in ["2026-02-30", "2026-03-29T02:30", "2026-02-30T09:00", "2026-02-30T09:00:00+01:00"] {
            #expect(
                throws: ToolError.nonexistentDate(argument: "d", value: text), "\(text)"
            ) { try DateParsing.parse(text, argument: "d", calendar: calendar) }
        }
    }

    @Test("Text that is no date is refused with the accepted forms")
    func badDates() {
        for text in ["tomorrow", "12/08/2026", "2026-08-12 09:00", "2026-13-01", ""] {
            #expect(throws: ToolError.badDate(argument: "d", value: text), "\(text)") {
                try DateParsing.parse(text, argument: "d", calendar: calendar)
            }
        }
        #expect(ToolError.badDate(argument: "d", value: "x").message.contains(DateParsing.acceptedForms))
    }
}

@Suite("MapKit names")
struct MapKitNamesTests {

    @Test("Every table has unique names that find their own value")
    func tables() {
        func check<Element: Equatable>(_ table: [(name: String, value: Element)], _ label: String) {
            #expect(Set(table.map(\.name)).count == table.count, "\(label)")
            for entry in table {
                #expect(MapKitNames.value(entry.name, in: table) == entry.value, "\(label) \(entry.name)")
                #expect(MapKitNames.name(entry.value, in: table) == entry.name, "\(label) \(entry.name)")
            }
        }
        check(MapKitNames.regionPriorities, "regionPriorities")
        check(MapKitNames.routeTransportTypes, "routeTransportTypes")
        check(MapKitNames.travelTimeTransportTypes, "travelTimeTransportTypes")
        check(MapKitNames.routePreferences, "routePreferences")
        check(MapKitNames.elevationStyles, "elevationStyles")
        check(MapKitNames.emphasisStyles, "emphasisStyles")
        check(MapKitNames.appearances, "appearances")
        check(MapKitNames.directionsModes, "directionsModes")
        check(MapKitNames.mapTypes, "mapTypes")
        check(MapKitNames.errors, "errors")
        check(MapKitNames.pointOfInterestCategories, "pointOfInterestCategories")
    }

    @Test("Option sets are the union of the names given, and an unknown name adds nothing")
    func unions() {
        let both = MapKitNames.union(["country", "locality", "nonsense"], in: MapKitNames.addressFilterOptions)
        #expect(both == [.country, .locality])
        #expect(MapKitNames.union([], in: MapKitNames.searchResultTypes).isEmpty)
    }

    @Test("A transport type is named, composed from its parts, or shown by its raw value")
    func transportTypeNames() {
        #expect(MapKitNames.transportType(.transit) == "transit")
        #expect(MapKitNames.transportType(.any) == "any")
        #expect(MapKitNames.transportType([.automobile, .walking]) == "automobile, walking")
        #expect(MapKitNames.transportType(.init(rawValue: 1 << 12)) == "MKDirectionsTransportType(4096)")
    }

    @Test("Transit is a travel-time transport type only")
    func transit() {
        #expect(!MapKitNames.routeTransportTypes.map(\.name).contains("transit"))
        #expect(MapKitNames.travelTimeTransportTypes.map(\.name).contains("transit"))
    }
}
