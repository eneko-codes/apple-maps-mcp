import AppKit
import CoreLocation
import GeoToolbox
import MapKit
import Synchronization

@MainActor
public final class SystemMapService: MapService {

    public init() {}

    public func search(_ request: SearchRequest) async throws -> PlacesResponse {
        let native = MKLocalSearch.Request()
        native.naturalLanguageQuery = request.naturalLanguageQuery
        if let region = request.region { native.region = Self.region(region) }
        if let priority = request.regionPriority {
            native.regionPriority = MapKitNames.value(priority, in: MapKitNames.regionPriorities) ?? .default
        }
        if let types = request.resultTypes {
            native.resultTypes = MapKitNames.union(types, in: MapKitNames.searchResultTypes)
        }
        native.pointOfInterestFilter = request.pointOfInterestFilter.map(Self.pointOfInterestFilter)
        native.addressFilter = request.addressFilter.map(Self.addressFilter)
        return try await Self.places {
            let response = try await MKLocalSearch(request: native).start()
            return PlacesResponse(
                mapItems: response.mapItems.map(Self.record), boundingRegion: Self.region(response.boundingRegion))
        }
    }

    public func completions(_ request: CompletionRequest) async throws -> [CompletionRecord] {
        let completer = MKLocalSearchCompleter()
        if let region = request.region { completer.region = Self.region(region) }
        if let priority = request.regionPriority {
            completer.regionPriority = MapKitNames.value(priority, in: MapKitNames.regionPriorities) ?? .default
        }
        if let types = request.resultTypes {
            completer.resultTypes = MapKitNames.union(types, in: MapKitNames.completerResultTypes)
        }
        completer.pointOfInterestFilter = request.pointOfInterestFilter.map(Self.pointOfInterestFilter)
        completer.addressFilter = request.addressFilter.map(Self.addressFilter)
        let waiter = CompleterWaiter()
        completer.delegate = waiter
        defer { completer.delegate = nil }
        return try await Self.translating {
            try await withCheckedThrowingContinuation { continuation in
                waiter.start(continuation, within: Configuration.completionWait)
                completer.queryFragment = request.queryFragment
            }
        }
    }

    public func pointsOfInterest(_ request: PointsOfInterestRequest) async throws -> PlacesResponse {
        let native: MKLocalPointsOfInterestRequest
        switch request.area {
        case .circle(let center, let radius):
            native = MKLocalPointsOfInterestRequest(center: Self.coordinate(center), radius: radius)
        case .region(let region):
            native = MKLocalPointsOfInterestRequest(coordinateRegion: Self.region(region))
        }
        native.pointOfInterestFilter = request.pointOfInterestFilter.map(Self.pointOfInterestFilter)
        return try await Self.places {
            let response = try await MKLocalSearch(request: native).start()
            return PlacesResponse(
                mapItems: response.mapItems.map(Self.record), boundingRegion: Self.region(response.boundingRegion))
        }
    }

    public func mapItem(_ reference: MapItemReference) async throws -> MapItemRecord {
        try await Self.translating { Self.record(try await self.resolve(reference)) }
    }

    public func geocode(_ request: GeocodingRequest) async throws -> PlacesResponse {
        guard let native = MKGeocodingRequest(addressString: request.addressString) else {
            throw ToolError.badArgument(name: "addressString", reason: "MapKit cannot geocode that text")
        }
        if let region = request.region { native.region = Self.region(region) }
        native.preferredLocale = request.preferredLocale.map(Locale.init(identifier:))
        return try await Self.places {
            PlacesResponse(mapItems: try await native.mapItems.map(Self.record), boundingRegion: nil)
        }
    }

    public func reverseGeocode(_ request: ReverseGeocodingRequest) async throws -> PlacesResponse {
        guard let native = MKReverseGeocodingRequest(location: Self.location(request.location)) else {
            throw ToolError.badArgument(name: "location", reason: "MapKit cannot reverse geocode that coordinate")
        }
        native.preferredLocale = request.preferredLocale.map(Locale.init(identifier:))
        return try await Self.places {
            PlacesResponse(mapItems: try await native.mapItems.map(Self.record), boundingRegion: nil)
        }
    }

    public func routes(_ request: DirectionsRequest) async throws -> RoutesResponse {
        try await Self.translating {
            let (native, journey) = try await self.directionsRequest(request)
            let response = try await MKDirections(request: native).calculate()
            return RoutesResponse(journey: journey, routes: response.routes.map(Self.record))
        }
    }

    public func travelTime(_ request: DirectionsRequest) async throws -> TravelTimeRecord {
        try await Self.translating {
            let (native, journey) = try await self.directionsRequest(request)
            let response = try await MKDirections(request: native).calculateETA()
            return TravelTimeRecord(
                journey: journey, expectedTravelTime: response.expectedTravelTime,
                distance: response.distance,
                expectedDepartureDate: response.expectedDepartureDate,
                expectedArrivalDate: response.expectedArrivalDate,
                transportType: MapKitNames.transportType(response.transportType))
        }
    }

    public func mapSnapshot(_ request: MapSnapshotRequest) async throws -> SnapshotImage {
        let options = MKMapSnapshotter.Options()
        switch request.view {
        case .region(let region):
            options.region = Self.region(region)
        case .camera(let camera):
            options.camera = Self.camera(camera)
        }
        if let configuration = request.preferredConfiguration {
            options.preferredConfiguration = Self.configuration(configuration)
        }
        options.size = NSSize(width: request.size.width, height: request.size.height)
        if let name = request.appearance {
            options.appearance = MapKitNames.value(name, in: MapKitNames.appearances).flatMap(NSAppearance.init(named:))
        }
        let snapshot = try await Self.translating { try await MKMapSnapshotter(options: options).start() }
        return try SnapshotEncoding.encode(snapshot.image, size: request.size)
    }

    public func lookAroundSnapshot(_ request: LookAroundRequest) async throws -> LookAroundResult {
        var place: MapItemRecord?
        let scene: MKLookAroundScene? = try await Self.translating {
            let sceneRequest: MKLookAroundSceneRequest
            switch request.place {
            case .identifier(let identifier):
                let item = try await self.resolve(MapItemReference.identifier(identifier))
                place = Self.record(item)
                sceneRequest = MKLookAroundSceneRequest(mapItem: item)
            case .location(let coordinate):
                sceneRequest = MKLookAroundSceneRequest(coordinate: Self.coordinate(coordinate))
            }
            return try await sceneRequest.scene
        }
        guard let scene else { return LookAroundResult(image: nil, place: place) }
        let options = MKLookAroundSnapshotter.Options()
        options.size = CGSize(width: request.size.width, height: request.size.height)
        options.pointOfInterestFilter = request.pointOfInterestFilter.map(Self.pointOfInterestFilter)
        let snapshot = try await Self.translating {
            try await MKLookAroundSnapshotter(scene: scene, options: options).snapshot
        }
        return LookAroundResult(image: try SnapshotEncoding.encode(snapshot.image, size: request.size), place: place)
    }

    public func openMaps(_ request: OpenMapsRequest) async throws -> OpenedMaps {
        var items: [MKMapItem] = []
        for place in request.mapItems {
            items.append(try await Self.translating { try await self.resolve(place) })
        }
        var options: [String: Any] = [:]
        if let mode = request.directionsMode, let value = MapKitNames.value(mode, in: MapKitNames.directionsModes) {
            options[MKLaunchOptionsDirectionsModeKey] = value
        }
        if let type = request.mapType, let value = MapKitNames.value(type, in: MapKitNames.mapTypes) {
            options[MKLaunchOptionsMapTypeKey] = NSNumber(value: value.rawValue)
        }
        if let showsTraffic = request.showsTraffic {
            options[MKLaunchOptionsShowsTrafficKey] = NSNumber(value: showsTraffic)
        }
        switch request.view {
        case .region(let region)?:
            options[MKLaunchOptionsMapCenterKey] = NSValue(mkCoordinate: Self.coordinate(region.center))
            options[MKLaunchOptionsMapSpanKey] = NSValue(
                mkCoordinateSpan: MKCoordinateSpan(
                    latitudeDelta: region.span.latitudeDelta, longitudeDelta: region.span.longitudeDelta))
        case .camera(let camera)?:
            options[MKLaunchOptionsCameraKey] = Self.camera(camera)
        case nil:
            break
        }
        let launchOptions = options
        let success = await withCheckedContinuation { continuation in
            MKMapItem.openMaps(with: items, launchOptions: launchOptions) { continuation.resume(returning: $0) }
        }
        return OpenedMaps(success: success, places: items.map(Self.record))
    }

    private func resolve(_ reference: MapItemReference) async throws -> MKMapItem {
        let request: MKMapItemRequest
        switch reference {
        case .identifier(let text):
            guard let identifier = MKMapItem.Identifier(rawValue: text) else { throw ToolError.mapItemNotFound }
            request = MKMapItemRequest(mapItemIdentifier: identifier)
        case .descriptor(let description):
            request = MKMapItemRequest(placeDescriptor: try Self.placeDescriptor(description))
        }
        do {
            return try await request.mapItem
        } catch {
            if Self.code(of: error) == .placemarkNotFound { throw ToolError.mapItemNotFound }
            throw error
        }
    }

    private func resolve(_ place: Place) async throws -> MKMapItem {
        switch place {
        case .identifier(let identifier): try await resolve(MapItemReference.identifier(identifier))
        case .location(let coordinate): MKMapItem(location: Self.location(coordinate), address: nil)
        }
    }

    private func directionsRequest(_ request: DirectionsRequest) async throws -> (MKDirections.Request, Journey) {
        let native = MKDirections.Request()
        let source = try await resolve(request.source)
        let destination = try await resolve(request.destination)
        native.source = source
        native.destination = destination
        if let type = request.transportType {
            native.transportType = MapKitNames.value(type, in: MapKitNames.travelTimeTransportTypes) ?? .any
        }
        native.requestsAlternateRoutes = request.requestsAlternateRoutes
        native.departureDate = request.departureDate
        native.arrivalDate = request.arrivalDate
        if let preference = request.tollPreference {
            native.tollPreference = MapKitNames.value(preference, in: MapKitNames.routePreferences) ?? .any
        }
        if let preference = request.highwayPreference {
            native.highwayPreference = MapKitNames.value(preference, in: MapKitNames.routePreferences) ?? .any
        }
        return (native, Journey(source: Self.record(source), destination: Self.record(destination)))
    }

    private static func placeDescriptor(_ description: PlaceDescription) throws -> PlaceDescriptor {
        var representations: [PlaceDescriptor.PlaceRepresentation] = []
        if let address = description.address { representations.append(.address(address)) }
        if let coordinate = description.coordinate { representations.append(.coordinate(Self.coordinate(coordinate))) }
        guard !representations.isEmpty else {
            throw ToolError.badArgument(name: "placeDescriptor", reason: "it holds no address and no coordinate")
        }
        let supporting: [PlaceDescriptor.SupportingPlaceRepresentation] =
            description.serviceIdentifiers.isEmpty ? [] : [.serviceIdentifiers(description.serviceIdentifiers)]
        return PlaceDescriptor(
            representations: representations, commonName: description.commonName, supportingRepresentations: supporting)
    }

    private static func code(of error: any Error) -> MKError.Code? {
        let bridged = error as NSError
        guard bridged.domain == MKError.errorDomain else { return nil }
        return MKError.Code(rawValue: UInt(bridged.code))
    }

    private static func translate(_ error: any Error) -> any Error {
        if error is ToolError { return error }
        if let code = code(of: error) {
            switch code {
            case .directionsNotFound: return ToolError.directionsNotFound
            case .placemarkNotFound: return ToolError.mapItemNotFound
            default:
                let name = MapKitNames.name(code, in: MapKitNames.errors) ?? "code \(code.rawValue)"
                return ToolError.mapKit(code: name, detail: (error as NSError).localizedDescription)
            }
        }
        let bridged = error as NSError
        return ToolError.mapKit(code: "\(bridged.domain)#\(bridged.code)", detail: bridged.localizedDescription)
    }

    private static func translating<Result>(_ work: () async throws -> Result) async throws -> Result {
        do {
            return try await work()
        } catch {
            throw translate(error)
        }
    }

    private static func places(_ work: () async throws -> PlacesResponse) async throws -> PlacesResponse {
        do {
            return try await work()
        } catch {
            if code(of: error) == .placemarkNotFound { return PlacesResponse(mapItems: [], boundingRegion: nil) }
            throw translate(error)
        }
    }

    private static func coordinate(_ value: Coordinate) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: value.latitude, longitude: value.longitude)
    }

    private static func location(_ value: Coordinate) -> CLLocation {
        CLLocation(latitude: value.latitude, longitude: value.longitude)
    }

    private static func region(_ value: Region) -> MKCoordinateRegion {
        MKCoordinateRegion(
            center: coordinate(value.center),
            span: MKCoordinateSpan(latitudeDelta: value.span.latitudeDelta, longitudeDelta: value.span.longitudeDelta))
    }

    private static func camera(_ value: Camera) -> MKMapCamera {
        MKMapCamera(
            lookingAtCenter: coordinate(value.centerCoordinate), fromDistance: value.centerCoordinateDistance,
            pitch: value.pitch, heading: value.heading)
    }

    private static func pointOfInterestFilter(_ filter: NameFilter) -> MKPointOfInterestFilter {
        let table = MapKitNames.pointOfInterestCategories
        switch filter {
        case .including(let names): return MKPointOfInterestFilter(including: names.compactMap { MapKitNames.value($0, in: table) })
        case .excluding(let names): return MKPointOfInterestFilter(excluding: names.compactMap { MapKitNames.value($0, in: table) })
        }
    }

    private static func addressFilter(_ filter: NameFilter) -> MKAddressFilter {
        let table = MapKitNames.addressFilterOptions
        switch filter {
        case .including(let names): return MKAddressFilter(including: MapKitNames.union(names, in: table))
        case .excluding(let names): return MKAddressFilter(excluding: MapKitNames.union(names, in: table))
        }
    }

    private static func configuration(_ value: MapConfiguration) -> MKMapConfiguration {
        let elevation = value.elevationStyle.flatMap { MapKitNames.value($0, in: MapKitNames.elevationStyles) } ?? .flat
        switch value.type {
        case "hybrid":
            let configuration = MKHybridMapConfiguration(elevationStyle: elevation)
            configuration.showsTraffic = value.showsTraffic
            configuration.pointOfInterestFilter = value.pointOfInterestFilter.map(pointOfInterestFilter)
            return configuration
        case "imagery":
            return MKImageryMapConfiguration(elevationStyle: elevation)
        default:
            let emphasis = value.emphasisStyle.flatMap { MapKitNames.value($0, in: MapKitNames.emphasisStyles) } ?? .default
            let configuration = MKStandardMapConfiguration(elevationStyle: elevation, emphasisStyle: emphasis)
            configuration.showsTraffic = value.showsTraffic
            configuration.pointOfInterestFilter = value.pointOfInterestFilter.map(pointOfInterestFilter)
            return configuration
        }
    }

    private static func coordinate(_ value: CLLocationCoordinate2D) -> Coordinate {
        Coordinate(latitude: value.latitude, longitude: value.longitude)
    }

    private static func region(_ value: MKCoordinateRegion) -> Region {
        Region(
            center: coordinate(value.center),
            span: Span(latitudeDelta: value.span.latitudeDelta, longitudeDelta: value.span.longitudeDelta))
    }

    private static func record(_ item: MKMapItem) -> MapItemRecord {
        let address = item.address.map {
            MapItemRecord.Address(fullAddress: $0.fullAddress, shortAddress: $0.shortAddress)
        }
        let representations = item.addressRepresentations.map {
            MapItemRecord.AddressRepresentations(
                cityName: $0.cityName, cityWithContext: $0.cityWithContext, regionName: $0.regionName,
                region: $0.region?.identifier)
        }
        return MapItemRecord(
            identifier: item.identifier?.rawValue,
            alternateIdentifiers: item.alternateIdentifiers.map(\.rawValue).sorted(),
            name: item.name, location: coordinate(item.location.coordinate), address: address,
            addressRepresentations: representations, phoneNumber: item.phoneNumber,
            url: item.url?.absoluteString, timeZone: item.timeZone?.identifier,
            pointOfInterestCategory: item.pointOfInterestCategory.map {
                MapKitNames.name($0, in: MapKitNames.pointOfInterestCategories) ?? $0.rawValue
            })
    }

    private static func record(_ route: MKRoute) -> RouteRecord {
        let polyline = route.polyline
        var coordinates = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: polyline.pointCount)
        polyline.getCoordinates(&coordinates, range: NSRange(location: 0, length: polyline.pointCount))
        return RouteRecord(
            name: route.name, distance: route.distance, expectedTravelTime: route.expectedTravelTime,
            transportType: MapKitNames.transportType(route.transportType), hasTolls: route.hasTolls,
            hasHighways: route.hasHighways, advisoryNotices: route.advisoryNotices,
            steps: route.steps.map {
                RouteRecord.Step(
                    instructions: $0.instructions, notice: $0.notice, distance: $0.distance,
                    transportType: MapKitNames.transportType($0.transportType))
            },
            polyline: coordinates.map(coordinate))
    }
}

private final class CompleterWaiter: NSObject, MKLocalSearchCompleterDelegate, Sendable {
    private struct State {
        var continuation: CheckedContinuation<[CompletionRecord], any Error>?
        var latest: [CompletionRecord]?
        var generation = 0
    }

    private let state = Mutex(State())

    func start(_ continuation: CheckedContinuation<[CompletionRecord], any Error>, within limit: Duration) {
        state.withLock { $0.continuation = continuation }
        let seconds = Double(limit.components.seconds)
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
            self.finish(.failure(ToolError.timedOut(seconds: Int(seconds))))
        }
    }

    private func finish(_ outcome: Result<[CompletionRecord], any Error>) {
        let continuation = state.withLock { state -> CheckedContinuation<[CompletionRecord], any Error>? in
            defer { state.continuation = nil }
            return state.continuation
        }
        continuation?.resume(with: outcome)
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let records = completer.results.map { completion in
            CompletionRecord(
                title: completion.title, subtitle: completion.subtitle,
                titleHighlightRanges: completion.titleHighlightRanges.map(Self.range),
                subtitleHighlightRanges: completion.subtitleHighlightRanges.map(Self.range))
        }
        let generation = state.withLock { state -> Int in
            state.latest = records
            state.generation += 1
            return state.generation
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + Configuration.completionSettle) {
            let latest = self.state.withLock { $0.generation == generation ? $0.latest : nil }
            if let latest { self.finish(.success(latest)) }
        }
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {
        finish(.failure(error))
    }

    private static func range(_ value: NSValue) -> CompletionRecord.HighlightRange {
        let range = value.rangeValue
        return CompletionRecord.HighlightRange(location: range.location, length: range.length)
    }
}
