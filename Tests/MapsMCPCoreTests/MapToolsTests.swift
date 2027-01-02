import Foundation
import Testing

@testable import MapsMCPCore

@Suite("Tool dispatch")
struct MapToolsTests {

    private static let readTools = ToolCatalog.all().map(\.name).filter { $0 != ToolCatalog.openInMapsName }

    @Test("Catalogue tools are well-formed and classified")
    func catalogue() {
        let names = ToolCatalog.all().map(\.name)
        #expect(names.count == 13)
        #expect(names.count == Set(names).count)
        for tool in ToolCatalog.all() {
            #expect(tool.description?.isEmpty == false)
            #expect(tool.title?.isEmpty == false)
            #expect(tool.name.hasPrefix("maps_"))
            #expect(tool.annotations.readOnlyHint == Self.readTools.contains(tool.name), "\(tool.name)")
            #expect(tool.annotations.destructiveHint == false)
        }
        #expect(ToolStandard.overlongDescriptions(ToolCatalog.all()).isEmpty)
    }

    @Test("No property declares its type as a union, at any depth")
    func scalarTypes() {
        func walk(_ value: Value, path: String) {
            guard let node = value.objectValue else { return }
            if let declared = node["type"] { #expect(declared.stringValue != nil, "\(path)") }
            for (key, child) in node["properties"]?.objectValue ?? [:] { walk(child, path: "\(path).\(key)") }
            if let items = node["items"] { walk(items, path: "\(path)[]") }
        }
        for tool in ToolCatalog.all() { walk(tool.inputSchema, path: tool.name) }
    }

    @Test("The names a schema offers are MapKit's, and the point of interest list holds all of this system's categories: 84 from macOS 27, 73 before")
    func names() {
        let expected = if #available(macOS 27.0, *) { 84 } else { 73 }
        let categories = MapKitNames.pointOfInterestCategories.map(\.name)
        #expect(categories.count == expected)
        #expect(Set(categories).count == expected)
        #expect(Set(MapKitNames.pointOfInterestCategories.map(\.value.rawValue)).count == expected)
    }

    @Test("An unknown tool and an argument a tool does not take are refused")
    func refusals() async {
        let unknown = await call("maps_delete")
        #expect(unknown.isError)
        let stray = await call(ToolCatalog.searchName, ["naturalLanguageQuery": "x", "query": "y"])
        #expect(stray.isError)
        #expect(stray.text.contains("'query' is not an argument of maps_search"))
    }

    @Test("Status reports the maximum radius and that requests leave this Mac")
    func status() async {
        let result = await call(ToolCatalog.statusName)
        #expect(!result.isError)
        #expect(result.json["maxRadius"] as? Double == Configuration.maxRadius)
        #expect(result.json["requestsLeaveThisMac"] as? Bool == true)
        #expect(result.notices.contains("leaves this Mac"))
    }

    @Test("A search passes every argument to the service and renders MapKit's names")
    func search() async throws {
        let service = FakeMapService()
        service.places = Fixtures.places(3)
        let result = await call(
            ToolCatalog.searchName,
            [
                "naturalLanguageQuery": "Eiffel Tower",
                "region": ["center": ["latitude": 48.85, "longitude": 2.29], "span": ["latitudeDelta": 0.1, "longitudeDelta": 0.2]],
                "regionPriority": "required", "resultTypes": ["pointOfInterest", "address"],
                "pointOfInterestFilter": ["including": ["landmark", "museum"]],
                "addressFilter": ["excluding": ["postalCode"]],
            ], service: service)
        #expect(!result.isError, "\(result.text)")
        let request = try #require(service.requests.first as? SearchRequest)
        #expect(request.naturalLanguageQuery == "Eiffel Tower")
        #expect(request.regionPriority == "required")
        #expect(request.resultTypes == ["pointOfInterest", "address"])
        #expect(request.pointOfInterestFilter == .including(["landmark", "museum"]))
        #expect(request.addressFilter == .excluding(["postalCode"]))
        #expect(request.region?.span.longitudeDelta == 0.2)
        let items = try #require(result.json["mapItems"] as? [[String: Any]])
        #expect(items.count == 3)
        for key in [
            "identifier", "alternateIdentifiers", "name", "location", "address", "addressRepresentations", "phoneNumber",
            "url", "timeZone", "pointOfInterestCategory",
        ] {
            #expect(items[0][key] != nil, "\(key)")
        }
        #expect(result.json["boundingRegion"] != nil)
    }

    @Test("A nil property is null, not left out")
    func nilIsNull() async throws {
        let service = FakeMapService()
        var bare = Fixtures.item(1)
        bare.address = nil
        bare.addressRepresentations = nil
        bare.phoneNumber = nil
        bare.pointOfInterestCategory = nil
        service.places = PlacesResponse(mapItems: [bare], boundingRegion: nil)
        let result = await call(ToolCatalog.searchName, ["naturalLanguageQuery": "x"], service: service)
        let item = try #require((result.json["mapItems"] as? [[String: Any]])?.first)
        #expect(item["address"] is NSNull)
        #expect(item["phoneNumber"] is NSNull)
        #expect(result.json["boundingRegion"] is NSNull)
    }

    @Test("regionPriority required needs a region, and a bad enumeration is refused")
    func searchRefusals() async {
        let needsRegion = await call(ToolCatalog.searchName, ["naturalLanguageQuery": "x", "regionPriority": "required"])
        #expect(needsRegion.isError)
        let badType = await call(ToolCatalog.searchName, ["naturalLanguageQuery": "x", "resultTypes": ["street"]])
        #expect(badType.isError)
        #expect(badType.text.contains("pointOfInterest"))
        let emptyTypes = await call(ToolCatalog.searchName, ["naturalLanguageQuery": "x", "resultTypes": []])
        #expect(emptyTypes.isError)
        let both = await call(
            ToolCatalog.searchName,
            ["naturalLanguageQuery": "x", "pointOfInterestFilter": ["including": ["cafe"], "excluding": ["bank"]]])
        #expect(both.isError)
        let missing = await call(ToolCatalog.searchName)
        #expect(missing.text.contains("naturalLanguageQuery"))
    }

    @Test("A region MapKit would reject is refused before the service is called")
    func invalidRegions() async {
        let service = FakeMapService()
        let invalid: [Value] = [
            ["center": ["latitude": 91, "longitude": 0], "span": ["latitudeDelta": 1, "longitudeDelta": 1]],
            ["center": ["latitude": 0, "longitude": 181], "span": ["latitudeDelta": 1, "longitudeDelta": 1]],
            ["center": ["latitude": 0, "longitude": 0], "span": ["latitudeDelta": 0, "longitudeDelta": 1]],
            ["center": ["latitude": 0, "longitude": 0], "span": ["latitudeDelta": 181, "longitudeDelta": 1]],
            ["center": ["latitude": 0, "longitude": 0], "span": ["latitudeDelta": 1, "longitudeDelta": 361]],
            ["center": ["latitude": 0], "span": ["latitudeDelta": 1, "longitudeDelta": 1]],
            ["center": ["latitude": 0, "longitude": 0, "altitude": 1], "span": ["latitudeDelta": 1, "longitudeDelta": 1]],
        ]
        for region in invalid {
            let result = await call(ToolCatalog.searchName, ["naturalLanguageQuery": "x", "region": region], service: service)
            #expect(result.isError, "\(region)")
        }
        #expect(service.calls.isEmpty)
    }

    @Test("Paging a search reads the kept response and does not ask the service again")
    func searchIsKept() async {
        let service = FakeMapService()
        service.places = Fixtures.places(12)
        let tools = MapTools(service: service, calendar: Fixtures.calendar)
        let first = await call(tools, ToolCatalog.searchName, ["naturalLanguageQuery": "x", "limit": 5])
        let second = await call(tools, ToolCatalog.searchName, ["naturalLanguageQuery": "x", "limit": 5, "offset": 5])
        #expect(first.notices.hasPrefix("Showing 1–5 of 12 map items. Pass offset=5"))
        #expect(second.notices.hasPrefix("Showing 6–10 of 12 map items. Pass offset=10"))
        #expect(service.calls == ["search"])
        let other = await call(tools, ToolCatalog.searchName, ["naturalLanguageQuery": "y"])
        #expect(!other.isError)
        #expect(service.calls == ["search", "search"])
    }

    @Test("A kept response expires")
    func keptResponseExpires() async throws {
        let service = FakeMapService()
        service.places = Fixtures.places(2)
        let tools = MapTools(service: service, calendar: Fixtures.calendar, responseLifetime: .milliseconds(50))
        _ = await call(tools, ToolCatalog.searchName, ["naturalLanguageQuery": "x"])
        try await Task.sleep(for: .milliseconds(120))
        _ = await call(tools, ToolCatalog.searchName, ["naturalLanguageQuery": "x"])
        #expect(service.calls == ["search", "search"])
    }

    @Test("A failed request is not kept")
    func failureNotKept() async {
        let service = FakeMapService()
        service.failure = ToolError.mapKit(code: "serverFailure", detail: "down")
        let tools = MapTools(service: service, calendar: Fixtures.calendar)
        let failed = await call(tools, ToolCatalog.searchName, ["naturalLanguageQuery": "x"])
        #expect(failed.isError)
        #expect(failed.text.contains("serverFailure"))
        service.failure = nil
        let again = await call(tools, ToolCatalog.searchName, ["naturalLanguageQuery": "x"])
        #expect(!again.isError)
        #expect(service.calls.count == 2)
    }

    @Test("A throttled request says to wait")
    func throttled() async {
        let service = FakeMapService()
        service.failure = ToolError.mapKit(code: "loadingThrottled", detail: "throttled")
        let result = await call(ToolCatalog.searchName, ["naturalLanguageQuery": "x"], service: service)
        #expect(result.text.contains("Wait a minute"))
    }

    @Test("A call that does not finish is abandoned with an error that says so")
    func timeout() async {
        let service = FakeMapService()
        service.delay = .seconds(5)
        let result = await call(ToolCatalog.searchName, ["naturalLanguageQuery": "x"], service: service, timeout: .milliseconds(100))
        #expect(result.isError)
        #expect(result.text.contains("did not finish"))
    }

    @Test("Completions carry their highlight ranges")
    func completions() async throws {
        let service = FakeMapService()
        service.completionRecords = [
            CompletionRecord(
                title: "Eiffel Tower", subtitle: "Paris", titleHighlightRanges: [.init(location: 0, length: 3)])
        ]
        let result = await call(ToolCatalog.completeSearchName, ["queryFragment": "Eif", "resultTypes": ["query"]], service: service)
        let row = try #require((result.json["results"] as? [[String: Any]])?.first)
        #expect(row["title"] as? String == "Eiffel Tower")
        #expect((row["titleHighlightRanges"] as? [[String: Int]])?.first == ["location": 0, "length": 3])
        let request = try #require(service.requests.first as? CompletionRequest)
        #expect(request.resultTypes == ["query"])
    }

    @Test("An area is a circle or a region, and the radius is moved to the maximum")
    func pointsOfInterest() async throws {
        let service = FakeMapService()
        service.places = Fixtures.places(2)
        let circle = await call(
            ToolCatalog.searchPointsOfInterestName,
            ["center": ["latitude": 48.85, "longitude": 2.29], "radius": .double(Configuration.maxRadius + 1000)],
            service: service)
        #expect(!circle.isError, "\(circle.text)")
        #expect(circle.notices.hasPrefix("radius="))
        guard case .circle(_, let radius)? = (service.requests.first as? PointsOfInterestRequest)?.area else {
            Issue.record("not a circle")
            return
        }
        #expect(radius == Configuration.maxRadius)
        for arguments: [String: Value] in [
            [:], ["center": ["latitude": 1, "longitude": 1]], ["radius": 100],
            [
                "center": ["latitude": 1, "longitude": 1], "radius": 100,
                "region": ["center": ["latitude": 1, "longitude": 1], "span": ["latitudeDelta": 1, "longitudeDelta": 1]],
            ],
        ] {
            let refused = await call(ToolCatalog.searchPointsOfInterestName, arguments, service: service)
            #expect(refused.isError, "\(arguments)")
        }
    }

    @Test("A map item is asked for by exactly one of identifier and placeDescriptor")
    func mapItem() async throws {
        let service = FakeMapService()
        let byIdentifier = await call(ToolCatalog.getMapItemName, ["identifier": "I1"], service: service)
        #expect(!byIdentifier.isError)
        #expect(byIdentifier.json["identifier"] as? String == Fixtures.item(0).identifier)
        let byDescriptor = await call(
            ToolCatalog.getMapItemName,
            [
                "placeDescriptor": [
                    "address": "Champ de Mars, Paris", "commonName": "Eiffel Tower",
                    "serviceIdentifiers": ["example": "123"],
                ]
            ], service: service)
        #expect(!byDescriptor.isError, "\(byDescriptor.text)")
        let reference = try #require(service.requests.last as? MapItemReference)
        #expect(
            reference
                == .descriptor(
                    PlaceDescription(
                        address: "Champ de Mars, Paris", coordinate: nil, commonName: "Eiffel Tower",
                        serviceIdentifiers: ["example": "123"])))
        let neither = await call(ToolCatalog.getMapItemName)
        #expect(neither.isError)
        let both = await call(
            ToolCatalog.getMapItemName,
            ["identifier": "I1", "placeDescriptor": ["coordinate": ["latitude": 1, "longitude": 1]]])
        #expect(both.isError)
    }

    @Test("A place descriptor MapKit would crash on is refused first")
    func descriptorCrashes() async {
        let service = FakeMapService()
        for descriptor: Value in [
            [:], ["address": ""], ["address": "   "], ["commonName": "Only a name"],
            ["serviceIdentifiers": ["example": "1"]], ["coordinate": ["latitude": 190, "longitude": -190]],
            ["address": "x", "serviceIdentifiers": ["": "1"]],
        ] {
            let result = await call(ToolCatalog.getMapItemName, ["placeDescriptor": descriptor], service: service)
            #expect(result.isError, "\(descriptor)")
        }
        #expect(service.calls.isEmpty)
    }

    @Test("Geocoding and reverse geocoding pass their arguments on")
    func geocoding() async throws {
        let service = FakeMapService()
        service.places = Fixtures.places(1)
        let forward = await call(
            ToolCatalog.geocodeName, ["addressString": "Champ de Mars, Paris", "preferredLocale": "fr-FR"], service: service)
        #expect(!forward.isError, "\(forward.text)")
        #expect((service.requests.first as? GeocodingRequest)?.preferredLocale == "fr-FR")
        let reverse = await call(
            ToolCatalog.reverseGeocodeName, ["location": ["latitude": 48.8584, "longitude": 2.2945]], service: service)
        #expect(!reverse.isError)
        #expect((service.requests.last as? ReverseGeocodingRequest)?.location == Coordinate(latitude: 48.8584, longitude: 2.2945))
        let badLocale = await call(
            ToolCatalog.geocodeName, ["addressString": "x", "preferredLocale": "not a locale"], service: service)
        #expect(badLocale.isError)
        let empty = await call(ToolCatalog.geocodeName, ["addressString": "  "], service: service)
        #expect(empty.isError)
    }

    @Test("Directions render routes with their steps, and transit is for travel times only")
    func directions() async throws {
        let service = FakeMapService()
        service.routeRecords = [Fixtures.route(steps: 3, points: 5)]
        var arguments = Fixtures.trip
        arguments["transportType"] = "walking"
        arguments["tollPreference"] = "avoid"
        arguments["requestsAlternateRoutes"] = true
        let result = await call(ToolCatalog.getDirectionsName, arguments, service: service)
        #expect(!result.isError, "\(result.text)")
        let routes = try #require(result.json["routes"] as? [[String: Any]])
        #expect((routes.first?["steps"] as? [Any])?.count == 3)
        #expect(routes.first?["hasTolls"] as? Bool == false)
        let request = try #require(service.requests.first as? DirectionsRequest)
        #expect(request.requestsAlternateRoutes)
        #expect(request.tollPreference == "avoid")
        arguments["transportType"] = "transit"
        let transit = await call(ToolCatalog.getDirectionsName, arguments, service: service)
        #expect(transit.isError)
        #expect(transit.text.contains("automobile, walking, cycling, any"))
        #expect(transit.text.contains(ToolCatalog.getTravelTimeName))
    }

    @Test("No route is an error that names the cause")
    func noRoute() async {
        let result = await call(ToolCatalog.getDirectionsName, Fixtures.trip)
        #expect(result.isError)
        #expect(result.text.contains("directionsNotFound"))
    }

    @Test("A place is exactly one of identifier and location, and the dates are exclusive")
    func placesAndDates() async {
        for arguments: [String: Value] in [
            ["source": ["identifier": "I1", "location": ["latitude": 1, "longitude": 1]], "destination": Fixtures.otherPlace],
            ["source": [:], "destination": Fixtures.otherPlace],
            ["source": Fixtures.place],
            Fixtures.trip.merging(["departureDate": "2026-08-12T09:00", "arrivalDate": "2026-08-12T10:00"]) { $1 },
            Fixtures.trip.merging(["departureDate": "2026-02-30"]) { $1 },
            Fixtures.trip.merging(["departureDate": "tomorrow"]) { $1 },
        ] {
            let result = await call(ToolCatalog.getTravelTimeName, arguments)
            #expect(result.isError, "\(arguments)")
        }
    }

    @Test("A travel time accepts transit and renders dates with this Mac's offset")
    func travelTime() async throws {
        let result = await call(ToolCatalog.getTravelTimeName, Fixtures.trip.merging(["transportType": "transit", "departureDate": "2026-08-12T09:00:00+02:00"]) { $1 })
        #expect(!result.isError, "\(result.text)")
        #expect(result.json["expectedTravelTime"] as? Double == 900)
        #expect((result.json["expectedDepartureDate"] as? String)?.hasSuffix("+02:00") == true)
    }

    @Test("A polyline pages its coordinates and refuses a route that does not exist")
    func polyline() async throws {
        let service = FakeMapService()
        service.routeRecords = [Fixtures.route(steps: 1, points: 7)]
        let first = await call(
            ToolCatalog.getRoutePolylineName, Fixtures.trip.merging(["limit": 3]) { $1 }, service: service)
        #expect(first.json["pointCount"] as? Int == 7)
        #expect((first.json["coordinates"] as? [Any])?.count == 3)
        #expect(first.notices.hasPrefix("Showing 1–3 of 7 coordinates. Pass offset=3"))
        let outOfRange = await call(
            ToolCatalog.getRoutePolylineName, Fixtures.trip.merging(["routeIndex": 1]) { $1 }, service: service)
        #expect(outOfRange.isError)
        #expect(outOfRange.text.contains("MapKit returned 1 route"))
        #expect(outOfRange.text.contains("requestsAlternateRoutes=true"))
    }

    @Test("A map snapshot returns text then one image, and wants a region or a camera")
    func snapshotMap() async throws {
        let service = FakeMapService()
        let camera: Value = [
            "centerCoordinate": ["latitude": 48.8584, "longitude": 2.2945], "centerCoordinateDistance": 500, "pitch": 60,
            "heading": 90,
        ]
        let result = await call(
            ToolCatalog.snapshotMapName,
            [
                "camera": camera,
                "preferredConfiguration": ["type": "hybrid", "elevationStyle": "realistic", "showsTraffic": true],
                "size": ["width": 5000, "height": 10], "appearance": "darkAqua",
            ], service: service)
        #expect(!result.isError, "\(result.text)")
        #expect(result.images == 1)
        #expect(result.notices.contains("size.width=5000 is outside 64–1568; 1568 was used."))
        #expect(result.notices.contains("size.height=10 is outside 64–1568; 64 was used."))
        let request = try #require(service.requests.first as? MapSnapshotRequest)
        #expect(request.size == ImageSize(width: 1568, height: 64))
        #expect(request.appearance == "darkAqua")
        #expect(result.json["camera"] != nil)
        let neither = await call(ToolCatalog.snapshotMapName)
        #expect(neither.isError)
        let both = await call(
            ToolCatalog.snapshotMapName,
            ["camera": camera, "region": ["center": ["latitude": 1, "longitude": 1], "span": ["latitudeDelta": 1, "longitudeDelta": 1]]])
        #expect(both.isError)
    }

    @Test("Configurations that MapKit's classes do not have are refused")
    func configurations() async {
        let region: Value = ["center": ["latitude": 1, "longitude": 1], "span": ["latitudeDelta": 1, "longitudeDelta": 1]]
        for configuration: Value in [
            ["type": "imagery", "showsTraffic": true], ["type": "hybrid", "emphasisStyle": "muted"],
            ["type": "satellite"], ["elevationStyle": "flat"],
        ] {
            let result = await call(
                ToolCatalog.snapshotMapName, ["region": region, "preferredConfiguration": configuration])
            #expect(result.isError, "\(configuration)")
        }
    }

    @Test("Look Around returns an image, or a text with no image where there is no scene")
    func lookAround() async throws {
        let service = FakeMapService()
        let found = await call(
            ToolCatalog.snapshotLookAroundName, ["coordinate": ["latitude": 48.8584, "longitude": 2.2945]], service: service)
        #expect(found.images == 1)
        service.image = nil
        let none = await call(ToolCatalog.snapshotLookAroundName, ["identifier": "I1"], service: service)
        #expect(!none.isError)
        #expect(none.images == 0)
        #expect(none.text.contains("no Look Around scene"))
        let both = await call(
            ToolCatalog.snapshotLookAroundName,
            ["identifier": "I1", "coordinate": ["latitude": 1, "longitude": 1]], service: service)
        #expect(both.isError)
    }

    @Test("Opening Maps takes up to two places with directions and says what MapKit reported")
    func open() async throws {
        let service = FakeMapService()
        let one = await call(
            ToolCatalog.openInMapsName,
            ["mapItems": [Fixtures.place], "directionsMode": "walking", "mapType": "hybrid", "showsTraffic": true,
             "mapCenter": ["latitude": 48.8, "longitude": 2.3], "mapSpan": ["latitudeDelta": 0.1, "longitudeDelta": 0.1]],
            service: service)
        #expect(one.json["success"] as? Bool == true, "\(one.text)")
        let request = try #require(service.requests.first as? OpenMapsRequest)
        #expect(request.view == .region(Region(center: Coordinate(latitude: 48.8, longitude: 2.3), span: Span(latitudeDelta: 0.1, longitudeDelta: 0.1))))
        let three = await call(
            ToolCatalog.openInMapsName,
            ["mapItems": [Fixtures.place, Fixtures.otherPlace, Fixtures.place], "directionsMode": "driving"], service: service)
        #expect(three.isError)
        let withoutMode = await call(
            ToolCatalog.openInMapsName, ["mapItems": [Fixtures.place, Fixtures.otherPlace, Fixtures.place]], service: service)
        #expect(!withoutMode.isError)
        let none = await call(ToolCatalog.openInMapsName, ["mapItems": []], service: service)
        #expect(none.isError)
        let centerAlone = await call(
            ToolCatalog.openInMapsName,
            ["mapItems": [Fixtures.place], "mapCenter": ["latitude": 1, "longitude": 1]], service: service)
        #expect(centerAlone.isError)
        service.opened = false
        let declined = await call(ToolCatalog.openInMapsName, ["mapItems": [Fixtures.place]], service: service)
        #expect(declined.json["success"] as? Bool == false)
    }

    @Test("An empty result says what its emptiness does not prove")
    func emptyResult() async {
        let result = await call(ToolCatalog.searchName, ["naturalLanguageQuery": "x"])
        #expect(result.notices.contains("does not show that the place does not exist"))
        let completions = await call(ToolCatalog.completeSearchName, ["queryFragment": "x"])
        #expect(completions.notices.hasPrefix("No completions were returned."))
    }

    @Test("A region past a pole is refused before MapKit sees it")
    func poles() async {
        let service = FakeMapService()
        let result = await call(
            ToolCatalog.searchName,
            ["naturalLanguageQuery": "x", "region": ["center": ["latitude": 89, "longitude": 0], "span": ["latitudeDelta": 20, "longitudeDelta": 1]]],
            service: service)
        #expect(result.isError)
        #expect(service.calls.isEmpty)
    }

    @Test("A route index is refused when negative, never moved")
    func negativeRouteIndex() async {
        let service = FakeMapService()
        service.routeRecords = [Fixtures.route(steps: 1, points: 3)]
        let result = await call(
            ToolCatalog.getRoutePolylineName, Fixtures.trip.merging(["routeIndex": -1]) { $1 }, service: service)
        #expect(result.isError)
        #expect(result.notices.isEmpty)
    }

    @Test("A polyline's pages chain and the last says that is all")
    func polylineChains() async {
        let service = FakeMapService()
        service.routeRecords = [Fixtures.route(steps: 1, points: 7)]
        let last = await call(
            ToolCatalog.getRoutePolylineName, Fixtures.trip.merging(["limit": 3, "offset": 6]) { $1 }, service: service)
        #expect(last.notices.hasPrefix("Showing 7–7 of 7 coordinates. That is all."))
        let past = await call(
            ToolCatalog.getRoutePolylineName, Fixtures.trip.merging(["offset": 7]) { $1 }, service: service)
        #expect(past.notices.hasPrefix("Showing 0 of 7 coordinates: offset=7 is past the end."))
    }

    @Test("An image drawn smaller than asked says so")
    func scaledImage() async {
        let service = FakeMapService()
        service.image = SnapshotImage(data: Fixtures.image.data, mimeType: "image/jpeg", size: ImageSize(width: 400, height: 300))
        let result = await call(
            ToolCatalog.snapshotMapName,
            ["region": ["center": ["latitude": 1, "longitude": 1], "span": ["latitudeDelta": 1, "longitudeDelta": 1]]],
            service: service)
        #expect(result.notices.contains("size 800×600 was asked"))
        #expect(result.notices.contains("400×300 was used"))
    }

    @Test("Opening Maps that times out says the places may already be showing")
    func openTimeout() async {
        let service = FakeMapService()
        service.delay = .seconds(5)
        let result = await call(
            ToolCatalog.openInMapsName, ["mapItems": [Fixtures.place]], service: service, timeout: .milliseconds(100))
        #expect(result.isError)
        #expect(result.text.contains("may already be showing"))
    }
}
