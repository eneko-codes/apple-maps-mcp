import Foundation
import Synchronization

@testable import MapsMCPCore

struct ToolResult: Sendable {
    var text: String
    var isError: Bool
    var images: Int
    var objects: [TouchedObject] = []
    var count = 0
    var failure: String?

    var json: [String: Any] {
        let start =
            text.hasPrefix("{")
            ? text.startIndex : (text.range(of: "\n\n{")?.lowerBound).map { text.index($0, offsetBy: 2) }
        guard let start, let data = String(text[start...]).data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return object
    }

    var notices: String {
        guard !text.hasPrefix("{"), let end = text.range(of: "\n\n{") else { return "" }
        return String(text[..<end.lowerBound])
    }
}

final class FakeMapService: MapService, @unchecked Sendable {
    var places = PlacesResponse(mapItems: [], boundingRegion: nil)
    var completionRecords: [CompletionRecord] = []
    var item = Fixtures.item(0)
    var routeRecords: [RouteRecord] = []
    var travel = Fixtures.travelTime
    var image: SnapshotImage? = Fixtures.image
    var opened = true
    var failure: (any Error)?
    var delay: Duration?

    private let log = Mutex<[String]>([])
    var calls: [String] { log.withLock { $0 } }
    private let received = Mutex<[any Sendable]>([])
    var requests: [any Sendable] { received.withLock { $0 } }

    private func record(_ name: String, _ request: any Sendable) async throws {
        log.withLock { $0.append(name) }
        received.withLock { $0.append(request) }
        if let delay { try await Task.sleep(for: delay) }
        if let failure { throw failure }
    }

    func search(_ request: SearchRequest) async throws -> PlacesResponse {
        try await record("search", request)
        return places
    }
    func completions(_ request: CompletionRequest) async throws -> [CompletionRecord] {
        try await record("completions", request)
        return completionRecords
    }
    func pointsOfInterest(_ request: PointsOfInterestRequest) async throws -> PlacesResponse {
        try await record("pointsOfInterest", request)
        return places
    }
    func mapItem(_ reference: MapItemReference) async throws -> MapItemRecord {
        try await record("mapItem", reference)
        return item
    }
    func geocode(_ request: GeocodingRequest) async throws -> PlacesResponse {
        try await record("geocode", request)
        return places
    }
    func reverseGeocode(_ request: ReverseGeocodingRequest) async throws -> PlacesResponse {
        try await record("reverseGeocode", request)
        return places
    }
    func routes(_ request: DirectionsRequest) async throws -> RoutesResponse {
        try await record("routes", request)
        return RoutesResponse(journey: Fixtures.journey, routes: routeRecords)
    }
    func travelTime(_ request: DirectionsRequest) async throws -> TravelTimeRecord {
        try await record("travelTime", request)
        return travel
    }
    func mapSnapshot(_ request: MapSnapshotRequest) async throws -> SnapshotImage {
        try await record("mapSnapshot", request)
        return image ?? Fixtures.image
    }
    func lookAroundSnapshot(_ request: LookAroundRequest) async throws -> LookAroundResult {
        try await record("lookAroundSnapshot", request)
        if case .identifier = request.place { return LookAroundResult(image: image, place: item) }
        return LookAroundResult(image: image, place: nil)
    }
    func openMaps(_ request: OpenMapsRequest) async throws -> OpenedMaps {
        try await record("openMaps", request)
        return OpenedMaps(success: opened, places: request.mapItems.map { _ in item })
    }
}

enum Fixtures {
    static let timeZone = TimeZone(identifier: "Europe/Paris")!

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    static let journey = Journey(source: item(100), destination: item(101))

    static let travelTime = TravelTimeRecord(
        journey: journey, expectedTravelTime: 900, distance: 1200,
        expectedDepartureDate: Date(timeIntervalSince1970: 1_786_000_000),
        expectedArrivalDate: Date(timeIntervalSince1970: 1_786_000_900), transportType: "walking")

    static let image = SnapshotImage(data: Data([0xFF, 0xD8, 0xFF, 0xD9]), mimeType: "image/jpeg", size: ImageSize(width: 800, height: 600))

    static func padded(_ index: Int) -> String { String(format: "%04d", index) }

    static func item(_ index: Int) -> MapItemRecord {
        MapItemRecord(
            identifier: "I\(String(format: "%016X", index))",
            alternateIdentifiers: ["A\(String(format: "%016X", index))", "B\(String(format: "%016X", index))"],
            name: "Invented landmark \(padded(index)) " + String(repeating: "x", count: 40),
            location: Coordinate(latitude: 48.8584 + Double(index) / 10_000, longitude: 2.2945),
            address: .init(
                fullAddress: "Invented Avenue \(padded(index)), 75007 Paris, France " + String(repeating: "y", count: 30),
                shortAddress: "Invented Avenue \(padded(index))"),
            addressRepresentations: .init(
                cityName: "Paris", cityWithContext: "Paris, Île-de-France", regionName: "France", region: "FR"),
            phoneNumber: "+33 0 00 00 00 00", url: "https://example.com/landmark/\(padded(index))",
            timeZone: "Europe/Paris", pointOfInterestCategory: "landmark")
    }

    static func places(_ count: Int) -> PlacesResponse {
        PlacesResponse(
            mapItems: (0..<count).map(item),
            boundingRegion: Region(
                center: Coordinate(latitude: 48.85, longitude: 2.29), span: Span(latitudeDelta: 0.1, longitudeDelta: 0.1)))
    }

    static func route(steps: Int, points: Int, name: String = "Invented Road") -> RouteRecord {
        RouteRecord(
            name: name, distance: 1000, expectedTravelTime: 600, transportType: "walking", hasTolls: false,
            hasHighways: false, advisoryNotices: [],
            steps: (0..<steps).map {
                .init(
                    instructions: "Invented step \(padded($0)) " + String(repeating: "s", count: 60), notice: nil,
                    distance: 10, transportType: "walking")
            },
            polyline: (0..<points).map { Coordinate(latitude: 48.0 + Double($0) / 100_000, longitude: 2.0) })
    }

    static let place: Value = ["location": ["latitude": 48.8584, "longitude": 2.2945]]
    static let otherPlace: Value = ["location": ["latitude": 48.8606, "longitude": 2.3376]]
    static let trip: [String: Value] = ["source": place, "destination": otherPlace]
}

func call(
    _ name: String, _ arguments: [String: Value] = [:], service: FakeMapService = FakeMapService(),
    timeout: Duration = Configuration.callTimeout, lifetime: Duration = Configuration.responseLifetime
) async -> ToolResult {
    let tools = MapTools(service: service, calendar: Fixtures.calendar, timeout: timeout, responseLifetime: lifetime)
    return await call(tools, name, arguments)
}

func call(_ tools: MapTools, _ name: String, _ arguments: [String: Value] = [:]) async -> ToolResult {
    let result = await tools.handle(.init(name: name, arguments: arguments))
    let images = result.content.filter { if case .image = $0 { true } else { false } }.count
    return ToolResult(
        text: result.text, isError: result.isError, images: images, objects: result.objects, count: result.count,
        failure: result.failure)
}
