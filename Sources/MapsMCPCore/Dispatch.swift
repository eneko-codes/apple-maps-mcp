import Foundation

enum PlacesKey: Hashable, Sendable {
    case search(SearchRequest)
    case pointsOfInterest(PointsOfInterestRequest)
    case geocode(GeocodingRequest)
    case reverseGeocode(ReverseGeocodingRequest)
}

struct Reply: Sendable {
    var blocks: [ToolOutput.Block]
    var objects: [TouchedObject] = []
    var count: Int?

    init(_ text: String, objects: [TouchedObject] = [], count: Int? = nil) {
        self.blocks = [.text(text)]
        self.objects = objects
        self.count = count
    }

    init(blocks: [ToolOutput.Block], count: Int) {
        self.blocks = blocks
        self.count = count
    }
}

public struct MapTools: ToolHandler {
    private let service: any MapService
    private let calendar: Calendar
    private let format: Format
    private let timeout: Duration
    private let places: ResponseCache<PlacesKey, PlacesResponse>
    private let routes: ResponseCache<DirectionsRequest, RoutesResponse>

    public init(
        service: any MapService,
        calendar: Calendar = .current,
        timeout: Duration = Configuration.callTimeout,
        responseLifetime: Duration = Configuration.responseLifetime
    ) {
        self.service = service
        self.calendar = calendar
        self.format = Format(calendar: calendar)
        self.timeout = timeout
        self.places = ResponseCache(lifetime: responseLifetime)
        self.routes = ResponseCache(lifetime: responseLifetime)
    }

    public func handle(_ parameters: ToolCall) async -> ToolOutput {
        let started = ContinuousClock.now
        let outcome = await Deadline.run(within: timeout) {
            do {
                return Result<Reply, any Error>.success(try await run(parameters))
            } catch {
                return .failure(error)
            }
        }
        switch outcome {
        case .success(let reply)?:
            return ToolOutput(content: reply.blocks, objects: reply.objects, count: reply.count)
        case .failure(let error)?:
            return failure(error, tool: parameters.name, since: started)
        case nil:
            let seconds = Int(timeout.components.seconds)
            return failure(
                parameters.name == ToolCatalog.openInMapsName
                    ? ToolError.openTimedOut(seconds: seconds) : ToolError.timedOut(seconds: seconds),
                tool: parameters.name, since: started)
        }
    }

    private func failure(_ error: any Error, tool: String, since started: ContinuousClock.Instant) -> ToolOutput {
        Diagnostics.toolFailed(tool, error: error, since: started)
        let bridged = error as NSError
        let message =
            (error as? ToolError)?.message
            ?? ToolError.mapKit(code: "\(bridged.domain)#\(bridged.code)", detail: bridged.localizedDescription).message
        return ToolOutput(failure: Diagnostics.kind(of: error), text: message)
    }

    private func run(_ parameters: ToolCall) async throws -> Reply {
        let arguments = Arguments(parameters.arguments, calendar: calendar)

        guard let tool = ToolCatalog.all().first(where: { $0.name == parameters.name }) else {
            throw ToolError.unknownTool(parameters.name)
        }
        let taken = (tool.inputSchema.objectValue?["properties"]?.objectValue ?? [:]).keys.sorted()
        if let stray = (parameters.arguments ?? [:]).keys.sorted().first(where: { !taken.contains($0) }) {
            throw ToolError.unknownArgument(name: stray, tool: tool.name, taken: taken)
        }

        switch parameters.name {
        case ToolCatalog.statusName: return Reply(status())
        case ToolCatalog.searchName: return try await search(arguments)
        case ToolCatalog.completeSearchName: return try await completeSearch(arguments)
        case ToolCatalog.searchPointsOfInterestName: return try await searchPointsOfInterest(arguments)
        case ToolCatalog.getMapItemName: return try await getMapItem(arguments)
        case ToolCatalog.geocodeName: return try await geocode(arguments)
        case ToolCatalog.reverseGeocodeName: return try await reverseGeocode(arguments)
        case ToolCatalog.getDirectionsName: return try await getDirections(arguments)
        case ToolCatalog.getRoutePolylineName: return try await getRoutePolyline(arguments)
        case ToolCatalog.getTravelTimeName: return try await getTravelTime(arguments)
        case ToolCatalog.snapshotMapName: return try await snapshotMap(arguments)
        case ToolCatalog.snapshotLookAroundName: return try await snapshotLookAround(arguments)
        case ToolCatalog.openInMapsName: return try await openInMaps(arguments)
        default: throw ToolError.unknownTool(parameters.name)
        }
    }

    private func status() -> String {
        let limits: Value = [
            "mapItemsPerPage": .int(Configuration.defaultMapItemLimit),
            "completionsPerPage": .int(Configuration.defaultCompletionLimit),
            "stepsPerPage": .int(Configuration.defaultStepLimit),
            "coordinatesPerPage": .int(Configuration.defaultCoordinateLimit),
            "imageSideMaximum": .int(Configuration.imageSideRange.upperBound),
            "imageBytesMaximum": .int(Configuration.longestImageBytes),
            "mostMapItemsOpenedInMaps": .int(Configuration.mostOpenedMapItems),
            "mostMapItemsOpenedWithDirections": .int(Configuration.mostOpenedWithDirections),
            "keptResponses": .int(Configuration.keptResponses),
            "keptResponseSeconds": .int(Int(Configuration.responseLifetime.components.seconds)),
            "callTimeoutSeconds": .int(Int(Configuration.callTimeout.components.seconds)),
        ]
        let value: Value = [
            "maxRadius": .double(Configuration.maxRadius),
            "requestsLeaveThisMac": true,
            "limits": limits,
        ]
        return ToolStandard.withNotices(
            ["Requests to MapKit go to Apple's maps servers; what is asked about leaves this Mac."],
            Format.json(value))
    }

    private func emptyNotice(_ things: String, count: Int, offset: Int) -> [String] {
        guard count == 0, offset == 0 else { return [] }
        return [
            """
            No \(things) were returned. That does not show that the place does not exist: MapKit may \
            not know it, and the region and the filters narrow what it looks for.
            """
        ]
    }

    private func mapItemsPage(
        _ response: PlacesResponse, page: (limit: Int, offset: Int), notices: [String], boundingRegion: Bool
    ) -> Reply {
        let shown = response.mapItems.dropFirst(page.offset).prefix(page.limit).count
        let text = ToolStandard.page(
            of: response.mapItems, limit: page.limit, offset: page.offset, things: "map items",
            notices: notices + emptyNotice("map items", count: response.mapItems.count, offset: page.offset)
        ) { rows in
            var fields: [String: Value] = ["mapItems": .array(rows.map { Format.value($0) })]
            if boundingRegion { fields["boundingRegion"] = Format.value(response.boundingRegion) }
            return Format.json(.object(fields))
        }
        return Reply(text, count: shown)
    }

    private func regionPriority(_ arguments: Arguments, region: Region?) throws -> String? {
        let priority = try arguments.optionalName("regionPriority", in: MapKitNames.regionPriorities.map(\.name))
        if priority == "required", region == nil {
            throw ToolError.badArgument(name: "regionPriority", reason: "required restricts results to a region; pass region")
        }
        return priority
    }

    private func search(_ arguments: Arguments) async throws -> Reply {
        let region = try arguments.optionalRegion("region")
        let request = SearchRequest(
            naturalLanguageQuery: try arguments.requiredString("naturalLanguageQuery"), region: region,
            regionPriority: try regionPriority(arguments, region: region),
            resultTypes: try arguments.optionalNames("resultTypes", in: MapKitNames.searchResultTypes.map(\.name)),
            pointOfInterestFilter: try arguments.pointOfInterestFilter(),
            addressFilter: try arguments.addressFilter())
        let page = try arguments.page(
            defaultLimit: Configuration.defaultMapItemLimit, limits: Configuration.mapItemLimitRange)
        let response = try await places.response(for: .search(request)) { try await service.search(request) }
        return mapItemsPage(response, page: page, notices: arguments.notices, boundingRegion: true)
    }

    private func completeSearch(_ arguments: Arguments) async throws -> Reply {
        let region = try arguments.optionalRegion("region")
        let request = CompletionRequest(
            queryFragment: try arguments.requiredString("queryFragment"), region: region,
            regionPriority: try regionPriority(arguments, region: region),
            resultTypes: try arguments.optionalNames("resultTypes", in: MapKitNames.completerResultTypes.map(\.name)),
            pointOfInterestFilter: try arguments.pointOfInterestFilter(),
            addressFilter: try arguments.addressFilter())
        let page = try arguments.page(
            defaultLimit: Configuration.defaultCompletionLimit, limits: Configuration.completionLimitRange)
        let completions = try await service.completions(request)
        let text = ToolStandard.page(
            of: completions, limit: page.limit, offset: page.offset, things: "completions",
            notices: arguments.notices + emptyNotice("completions", count: completions.count, offset: page.offset)
        ) { rows in
            Format.json(["results": .array(rows.map { Format.value($0) })])
        }
        return Reply(text, count: completions.dropFirst(page.offset).prefix(page.limit).count)
    }

    private func searchPointsOfInterest(_ arguments: Arguments) async throws -> Reply {
        let center = try arguments.optionalCoordinate("center")
        let radius = try arguments.radius()
        let region = try arguments.optionalRegion("region")
        let area: PointsOfInterestRequest.Area
        switch (center, radius, region) {
        case (let center?, let radius?, nil): area = .circle(center: center, radius: radius)
        case (nil, nil, let region?): area = .region(region)
        case (nil, nil, nil):
            throw ToolError.missingArgument("center and radius, or region")
        case (.some, .some, .some), (nil, .some, .some), (.some, nil, .some):
            throw ToolError.badArgument(name: "region", reason: "pass region, or center with radius, not both")
        default:
            throw ToolError.badArgument(name: "radius", reason: "center and radius go together")
        }
        let request = PointsOfInterestRequest(area: area, pointOfInterestFilter: try arguments.pointOfInterestFilter())
        let page = try arguments.page(
            defaultLimit: Configuration.defaultMapItemLimit, limits: Configuration.mapItemLimitRange)
        let response = try await places.response(for: .pointsOfInterest(request)) {
            try await service.pointsOfInterest(request)
        }
        return mapItemsPage(response, page: page, notices: arguments.notices, boundingRegion: true)
    }

    private func getMapItem(_ arguments: Arguments) async throws -> Reply {
        let identifier = try arguments.optionalString("identifier")
        let description = try arguments.placeDescription("placeDescriptor")
        let reference: MapItemReference
        switch (identifier, description) {
        case (let identifier?, nil): reference = .identifier(identifier)
        case (nil, let description?): reference = .descriptor(description)
        default:
            throw ToolError.badArgument(name: "identifier", reason: "pass exactly one of identifier and placeDescriptor")
        }
        let item = try await service.mapItem(reference)
        let named = identifier != nil ? Format.object(item) : nil
        return Reply(
            ToolStandard.withNotices(arguments.notices, Format.json(Format.value(item))),
            objects: named.map { [$0] } ?? [], count: 1)
    }

    private func geocode(_ arguments: Arguments) async throws -> Reply {
        let request = GeocodingRequest(
            addressString: try arguments.requiredString("addressString"), region: try arguments.optionalRegion("region"),
            preferredLocale: try arguments.preferredLocale())
        let page = try arguments.page(
            defaultLimit: Configuration.defaultMapItemLimit, limits: Configuration.mapItemLimitRange)
        let response = try await places.response(for: .geocode(request)) { try await service.geocode(request) }
        return mapItemsPage(response, page: page, notices: arguments.notices, boundingRegion: false)
    }

    private func reverseGeocode(_ arguments: Arguments) async throws -> Reply {
        let request = ReverseGeocodingRequest(
            location: try arguments.requiredCoordinate("location"), preferredLocale: try arguments.preferredLocale())
        let page = try arguments.page(
            defaultLimit: Configuration.defaultMapItemLimit, limits: Configuration.mapItemLimitRange)
        let response = try await places.response(for: .reverseGeocode(request)) {
            try await service.reverseGeocode(request)
        }
        return mapItemsPage(response, page: page, notices: arguments.notices, boundingRegion: false)
    }

    private func directionsRequest(
        _ arguments: Arguments, transportTypes: [String], alternates: Bool
    ) throws -> DirectionsRequest {
        let departure = try arguments.optionalDate("departureDate")
        let arrival = try arguments.optionalDate("arrivalDate")
        if departure != nil, arrival != nil {
            throw ToolError.badArgument(
                name: "arrivalDate", reason: "pass departureDate or arrivalDate, not both: MapKit takes one hint")
        }
        if !transportTypes.contains("transit"), try arguments.optionalString("transportType") == "transit" {
            throw ToolError.badArgument(
                name: "transportType",
                reason: "transit gives an estimate only; ask maps_get_travel_time for it, or use one of \(transportTypes.joined(separator: ", "))")
        }
        return DirectionsRequest(
            source: try arguments.requiredPlace("source"), destination: try arguments.requiredPlace("destination"),
            transportType: try arguments.optionalName("transportType", in: transportTypes),
            departureDate: departure, arrivalDate: arrival,
            requestsAlternateRoutes: alternates ? try arguments.bool("requestsAlternateRoutes") ?? false : false,
            tollPreference: try arguments.optionalName("tollPreference", in: MapKitNames.routePreferences.map(\.name)),
            highwayPreference: try arguments.optionalName(
                "highwayPreference", in: MapKitNames.routePreferences.map(\.name)))
    }

    private func getDirections(_ arguments: Arguments) async throws -> Reply {
        let request = try directionsRequest(
            arguments, transportTypes: MapKitNames.routeTransportTypes.map(\.name), alternates: true)
        let page = try arguments.page(defaultLimit: Configuration.defaultStepLimit, limits: Configuration.stepLimitRange)
        let response = try await routes.response(for: request) { try await service.routes(request) }
        let found = response.routes
        guard !found.isEmpty else { throw ToolError.directionsNotFound }
        let text = ToolStandard.fitting(page.limit) { size in
            var notices = arguments.notices
            let values = found.enumerated().map { index, route -> Value in
                let steps = Array(route.steps.dropFirst(page.offset).prefix(size))
                if let position = Notice.page(
                    offset: page.offset, count: steps.count, total: route.steps.count,
                    things: "steps of route \(index)")
                {
                    notices.append(position)
                }
                return Format.value(route, index: index, steps: steps)
            }
            var fields = Format.value(response.journey).objectValue ?? [:]
            fields["routes"] = .array(values)
            return ToolStandard.withNotices(notices, Format.json(.object(fields)))
        }
        return Reply(text, objects: journeyObjects(response.journey, request: request), count: found.count)
    }

    private func journeyObjects(_ journey: Journey, request: DirectionsRequest) -> [TouchedObject] {
        var named: [TouchedObject] = []
        if case .identifier = request.source, let object = Format.object(journey.source) { named.append(object) }
        if case .identifier = request.destination, let object = Format.object(journey.destination) { named.append(object) }
        return named
    }

    private func getRoutePolyline(_ arguments: Arguments) async throws -> Reply {
        let request = try directionsRequest(
            arguments, transportTypes: MapKitNames.routeTransportTypes.map(\.name), alternates: true)
        let routeIndex = try arguments.index("routeIndex")
        let page = try arguments.page(
            defaultLimit: Configuration.defaultCoordinateLimit, limits: Configuration.coordinateLimitRange)
        let response = try await routes.response(for: request) { try await service.routes(request) }
        let found = response.routes
        guard !found.isEmpty else { throw ToolError.directionsNotFound }
        guard found.indices.contains(routeIndex) else {
            throw ToolError.routeIndexOutOfRange(index: routeIndex, count: found.count)
        }
        let coordinates = found[routeIndex].polyline
        let text = ToolStandard.page(
            of: coordinates, limit: page.limit, offset: page.offset, things: "coordinates",
            notices: arguments.notices
        ) { rows in
            var fields = Format.value(response.journey).objectValue ?? [:]
            fields["routeIndex"] = .int(routeIndex)
            fields["routeName"] = .string(found[routeIndex].name)
            fields["pointCount"] = .int(coordinates.count)
            fields["coordinates"] = .array(rows.map { Format.value($0) })
            return Format.json(.object(fields))
        }
        return Reply(text, objects: journeyObjects(response.journey, request: request), count: 1)
    }

    private func getTravelTime(_ arguments: Arguments) async throws -> Reply {
        let request = try directionsRequest(
            arguments, transportTypes: MapKitNames.travelTimeTransportTypes.map(\.name), alternates: false)
        let record = try await service.travelTime(request)
        return Reply(
            ToolStandard.withNotices(arguments.notices, Format.json(format.value(record))),
            objects: journeyObjects(record.journey, request: request), count: 1)
    }

    private func imageBlocks(
        _ image: SnapshotImage, asked: ImageSize, described fields: [String: Value], notices: [String]
    ) -> Reply {
        var notices = notices
        if image.size != asked {
            notices.append(
                """
                size \(asked.width)×\(asked.height) was asked, but the JPEG would exceed \
                \(Configuration.longestImageBytes) bytes: \(image.size.width)×\(image.size.height) was used.
                """)
        }
        var fields = fields
        fields["size"] = Format.value(image.size)
        fields["mimeType"] = .string(image.mimeType)
        return Reply(
            blocks: [
                .text(ToolStandard.withNotices(notices, Format.json(.object(fields)))),
                .image(data: image.data.base64EncodedString(), mimeType: image.mimeType),
            ], count: 1)
    }

    private func snapshotMap(_ arguments: Arguments) async throws -> Reply {
        guard let view = try arguments.view() else {
            throw ToolError.missingArgument("region or camera")
        }
        let request = MapSnapshotRequest(
            view: view, preferredConfiguration: try arguments.mapConfiguration(), size: try arguments.size(),
            appearance: try arguments.optionalName("appearance", in: MapKitNames.appearances.map(\.name)))
        let image = try await service.mapSnapshot(request)
        let described = Format.value(view)
        return imageBlocks(image, asked: request.size, described: [described.key: described.value], notices: arguments.notices)
    }

    private func snapshotLookAround(_ arguments: Arguments) async throws -> Reply {
        let coordinate = try arguments.optionalCoordinate("coordinate")
        let identifier = try arguments.optionalString("identifier")
        let place: Place
        switch (coordinate, identifier) {
        case (let coordinate?, nil): place = .location(coordinate)
        case (nil, let identifier?): place = .identifier(identifier)
        default:
            throw ToolError.badArgument(name: "coordinate", reason: "pass exactly one of coordinate and identifier")
        }
        let request = LookAroundRequest(
            place: place, size: try arguments.size(), pointOfInterestFilter: try arguments.pointOfInterestFilter())
        let result = try await service.lookAroundSnapshot(request)
        var described: [String: Value] = [:]
        switch place {
        case .identifier: described["place"] = result.place.map { Format.value($0) } ?? .null
        case .location(let coordinate): described["coordinate"] = Format.value(coordinate)
        }
        guard let image = result.image else {
            let shown = Format.json(.object(described))
            return Reply(
                ToolStandard.withNotices(
                    arguments.notices,
                    "MapKit has no Look Around scene at that place: MKLookAroundSceneRequest.scene is nil.\n\n" + shown),
                count: 0)
        }
        return imageBlocks(image, asked: request.size, described: described, notices: arguments.notices)
    }

    private func openInMaps(_ arguments: Arguments) async throws -> Reply {
        let items = try arguments.places("mapItems", in: 1...Configuration.mostOpenedMapItems)
        let mode = try arguments.optionalName("directionsMode", in: MapKitNames.directionsModes.map(\.name))
        if mode != nil, items.count > Configuration.mostOpenedWithDirections {
            throw ToolError.badArgument(
                name: "mapItems",
                reason: "with directionsMode Maps takes at most \(Configuration.mostOpenedWithDirections) places")
        }
        let request = OpenMapsRequest(
            mapItems: items, directionsMode: mode,
            mapType: try arguments.optionalName("mapType", in: MapKitNames.mapTypes.map(\.name)),
            showsTraffic: try arguments.bool("showsTraffic"), view: try arguments.launchView())
        let opened = try await service.openMaps(request)
        let sentence =
            opened.success
            ? "Asked Maps to show \(opened.places.count) \(opened.places.count == 1 ? "place" : "places")\(mode.map { " as directions (\($0))" } ?? "")."
            : "Maps did not accept the request."
        let fields: [String: Value] = [
            "success": .bool(opened.success), "placesShown": .array(opened.places.map { Format.value($0) }),
        ]
        return Reply(
            ToolStandard.withNotices(arguments.notices + [sentence], Format.json(.object(fields))),
            count: opened.places.count)
    }
}
