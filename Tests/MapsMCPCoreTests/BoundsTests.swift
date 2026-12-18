import Foundation
import Testing

@testable import MapsMCPCore

@Suite("Bounds")
struct BoundsTests {

    private struct Listing: Sendable, CustomTestStringConvertible {
        var tool: String
        var things: String
        var limits: ClosedRange<Int>
        var defaultLimit: Int
        var arguments: [String: Value]
        var service: @Sendable (Int) -> FakeMapService
        var row: @Sendable (Int) -> String

        var testDescription: String { tool }

        func call(_ count: Int, _ extra: [String: Value] = [:]) async -> ToolResult {
            await MapsMCPCoreTests.call(tool, arguments.merging(extra) { $1 }, service: service(count))
        }

        func rows(in text: String, of count: Int) -> [Int] {
            (0..<count).filter { text.contains(row($0)) }
        }
    }

    private static func placesService(_ count: Int) -> FakeMapService {
        let service = FakeMapService()
        service.places = Fixtures.places(count)
        return service
    }

    private static let search = Listing(
        tool: ToolCatalog.searchName, things: "map items", limits: Configuration.mapItemLimitRange,
        defaultLimit: Configuration.defaultMapItemLimit, arguments: ["naturalLanguageQuery": "x"],
        service: placesService, row: { "Invented landmark \(Fixtures.padded($0)) " })

    private static let pointsOfInterest = Listing(
        tool: ToolCatalog.searchPointsOfInterestName, things: "map items", limits: Configuration.mapItemLimitRange,
        defaultLimit: Configuration.defaultMapItemLimit,
        arguments: ["center": ["latitude": 48.85, "longitude": 2.29], "radius": 500],
        service: placesService, row: { "Invented landmark \(Fixtures.padded($0)) " })

    private static let geocode = Listing(
        tool: ToolCatalog.geocodeName, things: "map items", limits: Configuration.mapItemLimitRange,
        defaultLimit: Configuration.defaultMapItemLimit, arguments: ["addressString": "x"],
        service: placesService, row: { "Invented landmark \(Fixtures.padded($0)) " })

    private static let reverse = Listing(
        tool: ToolCatalog.reverseGeocodeName, things: "map items", limits: Configuration.mapItemLimitRange,
        defaultLimit: Configuration.defaultMapItemLimit, arguments: ["location": ["latitude": 48.85, "longitude": 2.29]],
        service: placesService, row: { "Invented landmark \(Fixtures.padded($0)) " })

    private static let completions = Listing(
        tool: ToolCatalog.completeSearchName, things: "completions", limits: Configuration.completionLimitRange,
        defaultLimit: Configuration.defaultCompletionLimit, arguments: ["queryFragment": "x"],
        service: { count in
            let service = FakeMapService()
            service.completionRecords = (0..<count).map {
                CompletionRecord(
                    title: "Invented completion \(Fixtures.padded($0)) " + String(repeating: "t", count: 40),
                    subtitle: String(repeating: "s", count: 60),
                    titleHighlightRanges: [.init(location: 0, length: 3), .init(location: 5, length: 3)])
            }
            return service
        }, row: { "Invented completion \(Fixtures.padded($0)) " })

    private static let polyline = Listing(
        tool: ToolCatalog.getRoutePolylineName, things: "coordinates", limits: Configuration.coordinateLimitRange,
        defaultLimit: Configuration.defaultCoordinateLimit, arguments: Fixtures.trip,
        service: { count in
            let service = FakeMapService()
            service.routeRecords = [Fixtures.route(steps: 1, points: count)]
            return service
        }, row: { "\"latitude\":\(48.0 + Double($0) / 100_000)," })

    private static let all = [search, pointsOfInterest, geocode, reverse, completions]
    private static let paged = all + [polyline]

    @Test("A call with no optional argument returns one default page, announced before the data", arguments: paged)
    private func defaultPage(_ listing: Listing) async {
        let total = listing.defaultLimit + 5
        let result = await listing.call(total)
        #expect(!result.isError, "\(result.text.prefix(300))")
        #expect(
            result.notices.hasPrefix(
                "Showing 1–\(listing.defaultLimit) of \(total) \(listing.things). Pass offset=\(listing.defaultLimit) for the next page."))
        #expect(result.text.utf16.count <= ToolStandard.usualPage)
    }

    @Test("A page at its maximum fits a result, with the widest ordinary rows", arguments: paged)
    private func maximumPage(_ listing: Listing) async {
        let maximum = listing.limits.upperBound
        let result = await listing.call(maximum + 10, ["limit": .int(maximum)])
        #expect(result.notices.hasPrefix("Showing 1–\(maximum) of \(maximum + 10) \(listing.things)."))
        #expect(result.text.utf16.count <= ToolStandard.longestResult)
    }

    @Test("limit one past either end is moved, and the result says which", arguments: paged)
    private func limitPastItsRange(_ listing: Listing) async {
        let maximum = listing.limits.upperBound
        let over = await listing.call(maximum + 10, ["limit": .int(maximum + 1)])
        #expect(over.text.hasPrefix("limit=\(maximum + 1) is outside 1–\(maximum); \(maximum) was used.\n"))
        let under = await listing.call(maximum + 10, ["limit": .int(0)])
        #expect(under.text.hasPrefix("limit=0 is outside 1–\(maximum); 1 was used.\nShowing 1–1 of \(maximum + 10) "))
    }

    @Test("Each page starts where the last ended, and an offset past the end says so", arguments: all)
    private func pagesChain(_ listing: Listing) async {
        let first = await listing.call(7, ["limit": 3])
        #expect(listing.rows(in: first.text, of: 7) == [0, 1, 2])
        let last = await listing.call(7, ["limit": 3, "offset": 6])
        #expect(last.notices.hasPrefix("Showing 7–7 of 7 \(listing.things). That is all."))
        #expect(listing.rows(in: last.text, of: 7) == [6])
        let past = await listing.call(7, ["offset": 7])
        #expect(past.notices.hasPrefix("Showing 0 of 7 \(listing.things): offset=7 is past the end. That is all."))
    }

    @Test("A result that holds every row carries no notice", arguments: all)
    private func wholeListing(_ listing: Listing) async {
        let result = await listing.call(3)
        #expect(result.notices.isEmpty)
    }

    @Test("Directions page the steps of every route and say where the rest is")
    func steps() async {
        let service = FakeMapService()
        service.routeRecords = [Fixtures.route(steps: 70, points: 3), Fixtures.route(steps: 5, points: 3)]
        let result = await call(ToolCatalog.getDirectionsName, Fixtures.trip, service: service)
        #expect(result.notices.contains("Showing 1–\(Configuration.defaultStepLimit) of 70 steps of route 0. Pass offset=\(Configuration.defaultStepLimit)"))
        #expect(!result.notices.contains("route 1"))
        let next = await call(ToolCatalog.getDirectionsName, Fixtures.trip.merging(["offset": 60]) { $1 }, service: service)
        #expect(next.notices.contains("Showing 61–70 of 70 steps of route 0. That is all."))
        #expect(next.notices.contains("Showing 0 of 5 steps of route 1: offset=60 is past the end."))
        let maximum = await call(
            ToolCatalog.getDirectionsName, Fixtures.trip.merging(["limit": .int(Configuration.stepLimitRange.upperBound)]) { $1 },
            service: service)
        #expect(maximum.text.utf16.count <= ToolStandard.longestResult)
    }

    @Test("A page of rows too wide to fit holds fewer of them and says where to resume")
    func widePageShrinks() async throws {
        let service = FakeMapService()
        var places = Fixtures.places(30)
        let filler = String(repeating: "w", count: 3000)
        places.mapItems = places.mapItems.map {
            var item = $0
            item.name = (item.name ?? "") + filler
            return item
        }
        service.places = places
        let result = await call(
            ToolCatalog.searchName, ["naturalLanguageQuery": "x", "limit": .int(30)], service: service)
        #expect(result.text.utf16.count <= ToolStandard.longestResult)
        let shown = (result.json["mapItems"] as? [Any])?.count ?? 0
        #expect(shown > 0 && shown < 30)
        #expect(result.notices.hasPrefix("Showing 1–\(shown) of 30 map items. Pass offset=\(shown)"))
    }

    @Test("Instructions and every description are within the standard")
    func textsWithinTheStandard() {
        #expect(MapsMCPServer.instructions.utf16.count <= ToolStandard.longestDescription)
        for tool in ToolCatalog.all() {
            #expect((tool.description ?? "").utf16.count <= ToolStandard.longestDescription, "\(tool.name)")
        }
    }

    @Test("Every limit, range and timeout the descriptions state is the one enforced")
    func statedFigures() {
        let descriptions = Dictionary(uniqueKeysWithValues: ToolCatalog.all().map { ($0.name, $0.description ?? "") })
        #expect(descriptions[ToolCatalog.searchName]?.contains("\(Configuration.defaultMapItemLimit) map items to a page") == true)
        #expect(descriptions[ToolCatalog.completeSearchName]?.contains("\(Configuration.defaultCompletionLimit) completions to a page") == true)
        #expect(descriptions[ToolCatalog.getRoutePolylineName]?.contains("\(Configuration.defaultCoordinateLimit) coordinates") == true)
        let radius = ToolCatalog.searchPointsOfInterest.inputSchema.objectValue?["properties"]?.objectValue?["radius"]?
            .objectValue?["description"]?.stringValue
        #expect(radius?.contains("\(Int(Configuration.maxRadius))") == true)
        #expect(MapsMCPServer.instructions.contains("\(Configuration.callTimeout.components.seconds) seconds"))
        #expect(descriptions[ToolCatalog.snapshotMapName]?.contains("1.5 MB") == true)
        #expect(descriptions[ToolCatalog.snapshotLookAroundName]?.contains("1.5 MB") == true)
    }
}
