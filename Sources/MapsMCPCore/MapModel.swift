import Foundation

public struct Coordinate: Sendable, Hashable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

public struct Span: Sendable, Hashable {
    public var latitudeDelta: Double
    public var longitudeDelta: Double

    public init(latitudeDelta: Double, longitudeDelta: Double) {
        self.latitudeDelta = latitudeDelta
        self.longitudeDelta = longitudeDelta
    }
}

public struct Region: Sendable, Hashable {
    public var center: Coordinate
    public var span: Span

    public init(center: Coordinate, span: Span) {
        self.center = center
        self.span = span
    }
}

public enum NameFilter: Sendable, Hashable {
    case including([String])
    case excluding([String])
}

public struct SearchRequest: Sendable, Hashable {
    public var naturalLanguageQuery: String
    public var region: Region?
    public var regionPriority: String?
    public var resultTypes: [String]?
    public var pointOfInterestFilter: NameFilter?
    public var addressFilter: NameFilter?
}

public struct CompletionRequest: Sendable, Hashable {
    public var queryFragment: String
    public var region: Region?
    public var regionPriority: String?
    public var resultTypes: [String]?
    public var pointOfInterestFilter: NameFilter?
    public var addressFilter: NameFilter?
}

public struct PointsOfInterestRequest: Sendable, Hashable {
    public enum Area: Sendable, Hashable {
        case circle(center: Coordinate, radius: Double)
        case region(Region)
    }

    public var area: Area
    public var pointOfInterestFilter: NameFilter?
}

public struct PlaceDescription: Sendable, Hashable {
    public var address: String?
    public var coordinate: Coordinate?
    public var commonName: String?
    public var serviceIdentifiers: [String: String]
}

public enum MapItemReference: Sendable, Hashable {
    case identifier(String)
    case descriptor(PlaceDescription)
}

public struct GeocodingRequest: Sendable, Hashable {
    public var addressString: String
    public var region: Region?
    public var preferredLocale: String?
}

public struct ReverseGeocodingRequest: Sendable, Hashable {
    public var location: Coordinate
    public var preferredLocale: String?
}

public enum Place: Sendable, Hashable {
    case identifier(String)
    case location(Coordinate)
}

public struct DirectionsRequest: Sendable, Hashable {
    public var source: Place
    public var destination: Place
    public var transportType: String?
    public var departureDate: Date?
    public var arrivalDate: Date?
    public var requestsAlternateRoutes = false
    public var tollPreference: String?
    public var highwayPreference: String?
}

public struct Camera: Sendable, Hashable {
    public var centerCoordinate: Coordinate
    public var centerCoordinateDistance: Double
    public var pitch: Double
    public var heading: Double
}

public struct ImageSize: Sendable, Hashable {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

public struct MapConfiguration: Sendable, Hashable {
    public var type: String
    public var elevationStyle: String?
    public var emphasisStyle: String?
    public var showsTraffic = false
    public var pointOfInterestFilter: NameFilter?
}

public enum MapView: Sendable, Hashable {
    case region(Region)
    case camera(Camera)
}

public struct MapSnapshotRequest: Sendable, Hashable {
    public var view: MapView
    public var preferredConfiguration: MapConfiguration?
    public var size: ImageSize
    public var appearance: String?
}

public struct LookAroundRequest: Sendable, Hashable {
    public var place: Place
    public var size: ImageSize
    public var pointOfInterestFilter: NameFilter?
}

public struct OpenMapsRequest: Sendable, Hashable {
    public var mapItems: [Place]
    public var directionsMode: String?
    public var mapType: String?
    public var showsTraffic: Bool?
    public var view: MapView?
}

public struct MapItemRecord: Sendable, Equatable {
    public struct Address: Sendable, Equatable {
        public var fullAddress: String
        public var shortAddress: String?
    }

    public struct AddressRepresentations: Sendable, Equatable {
        public var cityName: String?
        public var cityWithContext: String?
        public var regionName: String?
        public var region: String?
    }

    public var identifier: String?
    public var alternateIdentifiers: [String] = []
    public var name: String?
    public var location: Coordinate
    public var address: Address?
    public var addressRepresentations: AddressRepresentations?
    public var phoneNumber: String?
    public var url: String?
    public var timeZone: String?
    public var pointOfInterestCategory: String?
}

public struct PlacesResponse: Sendable, Equatable {
    public var mapItems: [MapItemRecord]
    public var boundingRegion: Region?
}

public struct CompletionRecord: Sendable, Equatable {
    public struct HighlightRange: Sendable, Equatable {
        public var location: Int
        public var length: Int
    }

    public var title: String
    public var subtitle: String
    public var titleHighlightRanges: [HighlightRange] = []
    public var subtitleHighlightRanges: [HighlightRange] = []
}

public struct RouteRecord: Sendable, Equatable {
    public struct Step: Sendable, Equatable {
        public var instructions: String
        public var notice: String?
        public var distance: Double
        public var transportType: String
    }

    public var name: String
    public var distance: Double
    public var expectedTravelTime: Double
    public var transportType: String
    public var hasTolls: Bool
    public var hasHighways: Bool
    public var advisoryNotices: [String]
    public var steps: [Step]
    public var polyline: [Coordinate]
}

public struct Journey: Sendable, Equatable {
    public var source: MapItemRecord
    public var destination: MapItemRecord

    public init(source: MapItemRecord, destination: MapItemRecord) {
        self.source = source
        self.destination = destination
    }
}

public struct RoutesResponse: Sendable, Equatable {
    public var journey: Journey
    public var routes: [RouteRecord]

    public init(journey: Journey, routes: [RouteRecord]) {
        self.journey = journey
        self.routes = routes
    }
}

public struct TravelTimeRecord: Sendable, Equatable {
    public var journey: Journey
    public var expectedTravelTime: Double
    public var distance: Double
    public var expectedDepartureDate: Date
    public var expectedArrivalDate: Date
    public var transportType: String
}

public struct OpenedMaps: Sendable, Equatable {
    public var success: Bool
    public var places: [MapItemRecord]

    public init(success: Bool, places: [MapItemRecord]) {
        self.success = success
        self.places = places
    }
}

public struct LookAroundResult: Sendable, Equatable {
    public var image: SnapshotImage?
    public var place: MapItemRecord?

    public init(image: SnapshotImage?, place: MapItemRecord?) {
        self.image = image
        self.place = place
    }
}

public struct SnapshotImage: Sendable, Equatable {
    public var data: Data
    public var mimeType: String
    public var size: ImageSize
}

public protocol MapService: Sendable {
    func search(_ request: SearchRequest) async throws -> PlacesResponse
    func completions(_ request: CompletionRequest) async throws -> [CompletionRecord]
    func pointsOfInterest(_ request: PointsOfInterestRequest) async throws -> PlacesResponse
    func mapItem(_ reference: MapItemReference) async throws -> MapItemRecord
    func geocode(_ request: GeocodingRequest) async throws -> PlacesResponse
    func reverseGeocode(_ request: ReverseGeocodingRequest) async throws -> PlacesResponse
    func routes(_ request: DirectionsRequest) async throws -> RoutesResponse
    func travelTime(_ request: DirectionsRequest) async throws -> TravelTimeRecord
    func mapSnapshot(_ request: MapSnapshotRequest) async throws -> SnapshotImage
    func lookAroundSnapshot(_ request: LookAroundRequest) async throws -> LookAroundResult
    func openMaps(_ request: OpenMapsRequest) async throws -> OpenedMaps
}
