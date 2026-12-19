import Foundation
import Testing

@testable import MapsMCPCore

@Suite("What a call names, and what the log never holds")
struct LogTests {

    private static let typed = "Zorblax Street 12, Invented Town"

    private func invented(_ count: Int) -> FakeMapService {
        let service = FakeMapService()
        service.places = Fixtures.places(count)
        return service
    }

    @Test("A search, a geocode and a completion name no object and count what they returned")
    func typedTextIsNotAnObject() async {
        let search = await call(ToolCatalog.searchName, ["naturalLanguageQuery": .string(Self.typed)], service: invented(3))
        #expect(search.objects.isEmpty)
        #expect(search.count == 3)
        let geocode = await call(ToolCatalog.geocodeName, ["addressString": .string(Self.typed)], service: invented(2))
        #expect(geocode.objects.isEmpty)
        #expect(geocode.count == 2)
        let reverse = await call(ToolCatalog.reverseGeocodeName, ["location": ["latitude": 1, "longitude": 2]], service: invented(1))
        #expect(reverse.objects.isEmpty)
        let service = FakeMapService()
        service.completionRecords = [CompletionRecord(title: "Zorblax", subtitle: "Invented Town")]
        let completion = await call(ToolCatalog.completeSearchName, ["queryFragment": "Zorb"], service: service)
        #expect(completion.objects.isEmpty)
        #expect(completion.count == 1)
    }

    @Test("A map item looked up by identifier is named by name and address beside its identifier; one looked up by an address is not")
    func mapItemNamed() async {
        let service = FakeMapService()
        let byIdentifier = await call(ToolCatalog.getMapItemName, ["identifier": "I0000000000000000"], service: service)
        let item = Fixtures.item(0)
        #expect(byIdentifier.objects == [TouchedObject(name: "\(item.name ?? ""), Paris", identifier: item.identifier)])
        let byDescriptor = await call(
            ToolCatalog.getMapItemName, ["placeDescriptor": ["address": .string(Self.typed)]], service: service)
        #expect(byDescriptor.objects.isEmpty)
        #expect(byDescriptor.count == 1)
    }

    @Test("A log names a place by name and town, an unnamed one by its town, and never by street or coordinates")
    func logNamesCarryNoStreet() {
        var item = Fixtures.item(0)
        item.name = "Invented Cafe"
        #expect(Format.object(item)?.name == "Invented Cafe, Paris")
        item.name = nil
        #expect(Format.object(item)?.name == "an address in Paris")
        item.address = nil
        #expect(Format.object(item) == nil)
        let named = Format.object(Fixtures.item(1))?.name ?? ""
        #expect(!named.contains("Avenue") && !named.contains("48."))
    }

    @Test("A route names the places given by identifier, and a place given by coordinates names nothing")
    func routePlaces() async {
        let service = FakeMapService()
        service.routeRecords = [Fixtures.route(steps: 2, points: 3)]
        let byIdentifier = await call(
            ToolCatalog.getDirectionsName,
            ["source": ["identifier": "I0000000000000064"], "destination": ["identifier": "I0000000000000065"]], service: service)
        #expect(!byIdentifier.isError, "\(byIdentifier.text)")
        #expect(byIdentifier.objects == [Format.object(Fixtures.item(100)), Format.object(Fixtures.item(101))].compactMap { $0 })
        #expect(byIdentifier.count == 1)
        let byCoordinates = await call(ToolCatalog.getDirectionsName, Fixtures.trip, service: service)
        #expect(byCoordinates.objects.isEmpty)
        #expect(byCoordinates.count == 1)
        let polyline = await call(ToolCatalog.getRoutePolylineName, Fixtures.trip, service: service)
        #expect(polyline.objects.isEmpty)
        let time = await call(
            ToolCatalog.getTravelTimeName,
            ["source": ["identifier": "I0000000000000064"], "destination": ["location": ["latitude": 1, "longitude": 2]]],
            service: service)
        #expect(time.objects == [Format.object(Fixtures.item(100))].compactMap { $0 })
    }

    @Test("Directions, the geometry and the travel time say where the trip starts and ends, by name and address")
    func resultsEchoThePlaces() async {
        let service = FakeMapService()
        service.routeRecords = [Fixtures.route(steps: 1, points: 2)]
        let directions = await call(ToolCatalog.getDirectionsName, Fixtures.trip, service: service)
        let source = directions.json["source"] as? [String: Any]
        #expect(source?["name"] as? String == Fixtures.item(100).name)
        #expect((source?["address"] as? [String: Any])?["fullAddress"] as? String == Fixtures.item(100).address?.fullAddress)
        #expect(directions.json["destination"] != nil)
        let polyline = await call(ToolCatalog.getRoutePolylineName, Fixtures.trip, service: service)
        #expect(polyline.json["source"] != nil)
        #expect(polyline.json["routeName"] as? String == "Invented Road")
        let time = await call(ToolCatalog.getTravelTimeName, Fixtures.trip, service: service)
        #expect(time.json["destination"] != nil)
    }

    @Test("A failure carries its kind and names no object")
    func failureKind() async {
        let service = FakeMapService()
        service.failure = ToolError.mapItemNotFound
        let result = await call(ToolCatalog.getMapItemName, ["identifier": "I0000000000000000"], service: service)
        #expect(result.isError)
        #expect(result.failure == "ToolError.mapItemNotFound")
        #expect(result.objects.isEmpty)
    }

    @Test("A search text, an address and a coordinate never reach the log line")
    func logLineHoldsNoQuery() async throws {
        let lines = LockedLines()
        let tools = MapTools(service: invented(2), calendar: Fixtures.calendar)
        let handler = MapsMCPServer.handler(tools: tools, log: { lines.add($0) })
        for (name, arguments) in [
            ("maps_search", #"{"naturalLanguageQuery":"Zorblax Street 12"}"#),
            ("maps_geocode", #"{"addressString":"Zorblax Street 12"}"#),
            ("maps_reverse_geocode", #"{"location":{"latitude":12.3456,"longitude":65.4321}}"#),
        ] {
            let request = #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}},"name":"\#(name)","arguments":\#(arguments)}}"#
            _ = await handler.respond(to: request)
        }
        let logged = lines.all.joined(separator: "\n")
        #expect(logged.contains("\"tool\":\"maps_search\""))
        #expect(logged.contains("\"effect\":\"read\""))
        #expect(logged.contains("\"count\":2"))
        for word in ["Zorblax", "12.3456", "65.4321", "Invented landmark"] { #expect(!logged.contains(word), "\(word)") }
    }

    @Test("Opening Maps says in words how many places it asked Maps to show, and names them")
    func openReceipt() async {
        let result = await call(
            ToolCatalog.openInMapsName, ["mapItems": [["identifier": "I0000000000000000"]]], service: FakeMapService())
        #expect(!result.isError, "\(result.text)")
        #expect(result.notices.contains("Asked Maps to show 1 place."))
        let shown = result.json["placesShown"] as? [[String: Any]]
        #expect(shown?.first?["name"] as? String == Fixtures.item(0).name)
        #expect(result.json["success"] as? Bool == true)
        #expect(result.count == 1)
    }

    @Test("A Look Around image names the place it shows: the map item for an identifier, the coordinate for a coordinate")
    func lookAroundNamesThePlace() async {
        let service = FakeMapService()
        let byIdentifier = await call(ToolCatalog.snapshotLookAroundName, ["identifier": "I0000000000000000"], service: service)
        #expect((byIdentifier.json["place"] as? [String: Any])?["name"] as? String == Fixtures.item(0).name)
        let byCoordinate = await call(
            ToolCatalog.snapshotLookAroundName, ["coordinate": ["latitude": 48.5, "longitude": 2.5]], service: service)
        #expect((byCoordinate.json["coordinate"] as? [String: Any])?["latitude"] as? Double == 48.5)
        service.image = nil
        let none = await call(ToolCatalog.snapshotLookAroundName, ["identifier": "I0000000000000000"], service: service)
        #expect(none.text.contains("no Look Around scene"))
        #expect(none.text.contains(Fixtures.item(0).name ?? "-"))
        #expect(none.images == 0)
    }

    @Test("A span states and enforces its smallest and greatest values")
    func spanBounds() async {
        guard case .object(let schema) = ToolCatalog.snapshotMap.inputSchema,
            case .object(let properties)? = schema["properties"],
            case .object(let region)? = properties["region"],
            case .object(let regionProperties)? = region["properties"],
            case .object(let span)? = regionProperties["span"],
            case .object(let spanProperties)? = span["properties"],
            case .object(let latitude)? = spanProperties["latitudeDelta"]
        else {
            Issue.record("no span")
            return
        }
        #expect(latitude["minimum"] == .double(Configuration.smallestDelta))
        #expect(latitude["maximum"] == .double(Configuration.greatestLatitudeDelta))
        let region0: Value = ["center": ["latitude": 1, "longitude": 1], "span": ["latitudeDelta": 0.000001, "longitudeDelta": 1]]
        let tooSmall = await call(ToolCatalog.snapshotMapName, ["region": region0])
        #expect(tooSmall.isError)
    }

    @Test("Every tool declares an effect and a kind, and only opening Maps changes anything")
    func effects() {
        for tool in ToolCatalog.all() {
            #expect(!tool.objectKind.isEmpty, "\(tool.name)")
            #expect((tool.effect == .read) == (tool.name != ToolCatalog.openInMapsName), "\(tool.name)")
        }
        #expect(ToolCatalog.openInMaps.effect == .update)
        #expect(ToolCatalog.openInMaps.unconfirmedBecause?.isEmpty == false)
    }

    @Test("Each argument that takes an identifier names the tools that give one")
    func identifiersNameTheirSource() {
        func walk(_ value: Value, path: String) {
            guard let node = value.objectValue else { return }
            for (key, child) in node["properties"]?.objectValue ?? [:] {
                if key == "identifier" {
                    let text = child.objectValue?["description"]?.stringValue ?? ""
                    #expect(text.contains("maps_search"), "\(path).\(key)")
                }
                walk(child, path: "\(path).\(key)")
            }
            if let items = node["items"] { walk(items, path: "\(path)[]") }
        }
        for tool in ToolCatalog.all() { walk(tool.inputSchema, path: tool.name) }
    }
}

final class LockedLines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    func add(_ line: String) { lock.withLock { lines.append(line) } }

    var all: [String] { lock.withLock { lines } }
}
