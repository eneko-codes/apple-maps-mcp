import Foundation

public enum ToolCatalog {

    public static let statusName = "maps_status"
    public static let searchName = "maps_search"
    public static let completeSearchName = "maps_complete_search"
    public static let searchPointsOfInterestName = "maps_search_points_of_interest"
    public static let getMapItemName = "maps_get_map_item"
    public static let geocodeName = "maps_geocode"
    public static let reverseGeocodeName = "maps_reverse_geocode"
    public static let getDirectionsName = "maps_get_directions"
    public static let getRoutePolylineName = "maps_get_route_polyline"
    public static let getTravelTimeName = "maps_get_travel_time"
    public static let snapshotMapName = "maps_snapshot_map"
    public static let snapshotLookAroundName = "maps_snapshot_look_around"
    public static let openInMapsName = "maps_open_in_maps"

    public static func all() -> [Tool] {
        [
            status, search, completeSearch, searchPointsOfInterest, getMapItem, geocode, reverseGeocode,
            getDirections, getRoutePolyline, getTravelTime, snapshotMap, snapshotLookAround, openInMaps,
        ]
    }

    private static func object(properties: [String: Value], required: [String] = [], description: String? = nil)
        -> Value
    {
        var schema: [String: Value] = [
            "type": "object",
            "properties": .object(properties),
            "additionalProperties": false,
        ]
        if !required.isEmpty { schema["required"] = .array(required.map { .string($0) }) }
        if let description { schema["description"] = .string(description) }
        return .object(schema)
    }

    private static func string(_ description: String) -> Value {
        ["type": "string", "description": .string(description)]
    }

    private static func names(_ values: [String], _ description: String) -> Value {
        ["type": "string", "enum": .array(values.map { .string($0) }), "description": .string(description)]
    }

    private static func namesList(_ values: [String], _ description: String) -> Value {
        [
            "type": "array", "items": ["type": "string", "enum": .array(values.map { .string($0) })],
            "minItems": 1, "description": .string(description),
        ]
    }

    private static func number(_ description: String) -> Value {
        ["type": "number", "description": .string(description)]
    }

    private static func bounded(_ description: String, range: ClosedRange<Double>) -> Value {
        [
            "type": "number", "description": .string(description), "minimum": .double(range.lowerBound),
            "maximum": .double(range.upperBound),
        ]
    }

    private static func integer(_ description: String, range: ClosedRange<Int>, default defaultValue: Int) -> Value {
        [
            "type": "integer", "description": .string(description), "minimum": .int(range.lowerBound),
            "maximum": .int(range.upperBound), "default": .int(defaultValue),
        ]
    }

    private static func boolean(_ description: String) -> Value {
        ["type": "boolean", "description": .string(description)]
    }

    private static func limit(_ things: String, range: ClosedRange<Int>, default defaultValue: Int) -> Value {
        integer("Number of \(things) to list.", range: range, default: defaultValue)
    }

    private static func offset(_ things: String) -> Value {
        integer("Number of \(things) to skip.", range: Configuration.offsetRange, default: 0)
    }

        private static let coordinateProperties: [String: Value] = [
        "latitude": ["type": "number", "minimum": -90, "maximum": 90, "description": "Degrees north of the equator."],
        "longitude": ["type": "number", "minimum": -180, "maximum": 180, "description": "Degrees east of the Greenwich meridian."],
    ]

    private static func coordinate(_ description: String) -> Value {
        object(
            properties: coordinateProperties, required: ["latitude", "longitude"],
            description: description)
    }

    private static let span = object(
        properties: [
            "latitudeDelta": bounded(
                "Degrees north to south.",
                range: Configuration.smallestDelta...Configuration.greatestLatitudeDelta),
            "longitudeDelta": bounded(
                "Degrees west to east.",
                range: Configuration.smallestDelta...Configuration.greatestLongitudeDelta),
        ], required: ["latitudeDelta", "longitudeDelta"], description: "How much of the map the region covers.")

    private static func region(_ description: String) -> Value {
        object(
            properties: ["center": coordinate("The middle of the region."), "span": span],
            required: ["center", "span"], description: description)
    }

    private static let camera = object(
        properties: [
            "centerCoordinate": coordinate("The point the camera looks at."),
            "centerCoordinateDistance": bounded("Metres from the center.", range: Configuration.cameraDistanceRange),
            "pitch": bounded("Degrees from straight down.", range: Configuration.pitchRange),
            "heading": bounded("Degrees clockwise from north.", range: Configuration.headingRange),
        ], required: ["centerCoordinate", "centerCoordinateDistance"], description: "The camera viewing the map.")

    private static func filter(_ values: [String], noun: String, type: String) -> Value {
        object(
            properties: [
                "including": namesList(values, "Only these \(noun) are kept."),
                "excluding": namesList(values, "All \(noun) but these are kept."),
            ], description: type)
    }

    private static let pointOfInterestFilter = filter(
        MapKitNames.pointOfInterestCategories.map(\.name), noun: "categories",
        type: "Which point of interest categories to keep.")

    private static let addressFilter = filter(
        MapKitNames.addressFilterOptions.map(\.name), noun: "address parts",
        type: "Which address parts to keep.")

    private static let regionPriority = names(
        MapKitNames.regionPriorities.map(\.name),
        "Whether region is a hint or a limit.")

    private static let preferredLocale = string(
        "Locale the results are written in.")

    private static func place(_ role: String) -> Value {
        object(
            properties: [
                "identifier": string(
                    "A map item identifier."),
                "location": coordinate("A coordinate."),
            ], description: role)
    }

    private static let place = object(
        properties: [
            "identifier": string(
                "A map item identifier."),
            "location": coordinate("A coordinate."),
        ], description: "A place.")

    private static let size = object(
        properties: [
            "width": integer(
                "Pixels.", range: Configuration.imageSideRange, default: Configuration.defaultImageWidth),
            "height": integer(
                "Pixels.", range: Configuration.imageSideRange, default: Configuration.defaultImageHeight),
        ], description: "The size of the image.")

    private static let readOnly = Tool.Annotations(
        readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)

    private static let readsFromApple = Tool.Annotations(
        readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: true)

    static let status = Tool(
        name: statusName,
        title: "Maps status",
        description: "Reports the limits this server keeps to.",
        inputSchema: object(properties: [:]),
        annotations: readOnly, effect: .read, on: "limit")

    static let search = Tool(
        name: searchName,
        title: "Search for places",
        description: "Searches Apple Maps for places matching a text query.",
        inputSchema: object(
            properties: [
                "naturalLanguageQuery": string("What to look for."),
                "region": region("A hint about where to look."),
                "regionPriority": regionPriority,
                "resultTypes": namesList(
                    MapKitNames.searchResultTypes.map(\.name),
                    "Kinds of result to keep."),
                "pointOfInterestFilter": pointOfInterestFilter,
                "addressFilter": addressFilter,
                "limit": limit(
                    "map items", range: Configuration.mapItemLimitRange, default: Configuration.defaultMapItemLimit),
                "offset": offset("map items"),
            ], required: ["naturalLanguageQuery"]),
        annotations: readsFromApple, effect: .read, on: "map item")

    static let completeSearch = Tool(
        name: completeSearchName,
        title: "Complete a search",
        description: "Suggests completions for a partly typed place search.",
        inputSchema: object(
            properties: [
                "queryFragment": string("The text typed so far."),
                "region": region("A hint about where to look."),
                "regionPriority": regionPriority,
                "resultTypes": namesList(
                    MapKitNames.completerResultTypes.map(\.name),
                    "Kinds of suggestion to keep."),
                "pointOfInterestFilter": pointOfInterestFilter,
                "addressFilter": addressFilter,
                "limit": limit(
                    "completions", range: Configuration.completionLimitRange,
                    default: Configuration.defaultCompletionLimit),
                "offset": offset("completions"),
            ], required: ["queryFragment"]),
        annotations: readsFromApple, effect: .read, on: "completion")

    static let searchPointsOfInterest = Tool(
        name: searchPointsOfInterestName,
        title: "Search points of interest",
        description: "Lists points of interest in a circle or a region.",
        inputSchema: object(
            properties: [
                "center": coordinate("The middle of the circle."),
                "radius": bounded("Metres from center.", range: Configuration.radiusRange),
                "region": region("The area, instead of center and radius."),
                "pointOfInterestFilter": pointOfInterestFilter,
                "limit": limit(
                    "map items", range: Configuration.mapItemLimitRange, default: Configuration.defaultMapItemLimit),
                "offset": offset("map items"),
            ]),
        annotations: readsFromApple, effect: .read, on: "map item")

    static let getMapItem = Tool(
        name: getMapItemName,
        title: "Get a map item",
        description: "Resolves a map item identifier or a place descriptor into one full map item.",
        inputSchema: object(properties: [
            "identifier": string("A map item identifier."),
            "placeDescriptor": object(
                properties: [
                    "address": string("A postal address as one text."),
                    "coordinate": coordinate("A coordinate."),
                    "commonName": string("The name people use for the place."),
                    "serviceIdentifiers": [
                        "type": "object", "additionalProperties": ["type": "string"],
                        "description": "A map service provider's own identifier for the place, by provider name.",
                    ],
                ], description: "A place described by an address, a coordinate or both."),
        ]),
        annotations: readsFromApple, effect: .read, on: "map item")

    static let geocode = Tool(
        name: geocodeName,
        title: "Geocode an address",
        description: "Turns a postal address into map items with coordinates.",
        inputSchema: object(
            properties: [
                "addressString": string("A postal address as text."),
                "region": region("A hint about where the address is."),
                "preferredLocale": preferredLocale,
                "limit": limit(
                    "map items", range: Configuration.mapItemLimitRange, default: Configuration.defaultMapItemLimit),
                "offset": offset("map items"),
            ], required: ["addressString"]),
        annotations: readsFromApple, effect: .read, on: "map item")

    static let reverseGeocode = Tool(
        name: reverseGeocodeName,
        title: "Reverse geocode a coordinate",
        description: "Turns a coordinate into the map items and addresses there.",
        inputSchema: object(
            properties: [
                "location": coordinate("The coordinate to look up."),
                "preferredLocale": preferredLocale,
                "limit": limit(
                    "map items", range: Configuration.mapItemLimitRange, default: Configuration.defaultMapItemLimit),
                "offset": offset("map items"),
            ], required: ["location"]),
        annotations: readsFromApple, effect: .read, on: "map item")

    private static func directionsProperties(transportTypes: [String], alternates: Bool) -> [String: Value] {
        var properties: [String: Value] = [
            "source": place("Where the trip starts."),
            "destination": place("Where the trip ends."),
            "transportType": names(
                transportTypes,
                "How the trip is made."),
            "departureDate": string(
                "When the trip starts, in ISO 8601."),
            "arrivalDate": string("When the trip should end, in ISO 8601."),
            "tollPreference": names(MapKitNames.routePreferences.map(\.name), "Whether to prefer or avoid tolls."),
            "highwayPreference": names(
                MapKitNames.routePreferences.map(\.name), "Whether to prefer or avoid highways."),
        ]
        if alternates {
            properties["requestsAlternateRoutes"] = boolean(
                "Whether to return alternate routes.")
        }
        return properties
    }

    private static let routeTransportTypes = MapKitNames.routeTransportTypes.map(\.name)
    private static let travelTimeTransportTypes = MapKitNames.travelTimeTransportTypes.map(\.name)

    static let getDirections = Tool(
        name: getDirectionsName,
        title: "Get directions",
        description: "Calculates routes with their steps between two places.",
        inputSchema: {
            var properties = directionsProperties(transportTypes: routeTransportTypes, alternates: true)
            properties["limit"] = limit(
                "steps of each route", range: Configuration.stepLimitRange, default: Configuration.defaultStepLimit)
            properties["offset"] = offset("steps of each route")
            return object(properties: properties, required: ["source", "destination"])
        }(),
        annotations: readsFromApple, effect: .read, on: "route")

    static let getRoutePolyline = Tool(
        name: getRoutePolylineName,
        title: "Get a route's geometry",
        description: "Gets the coordinates that draw one route between two places.",
        inputSchema: {
            var properties = directionsProperties(transportTypes: routeTransportTypes, alternates: true)
            properties["routeIndex"] = [
                "type": "integer", "minimum": 0, "default": 0,
                "description": "Which route to read, counting from 0.",
            ]
            properties["limit"] = limit(
                "coordinates", range: Configuration.coordinateLimitRange, default: Configuration.defaultCoordinateLimit)
            properties["offset"] = offset("coordinates")
            return object(properties: properties, required: ["source", "destination"])
        }(),
        annotations: readsFromApple, effect: .read, on: "route")

    static let getTravelTime = Tool(
        name: getTravelTimeName,
        title: "Get a travel time",
        description: "Estimates the travel time and distance between two places.",
        inputSchema: object(
            properties: directionsProperties(transportTypes: travelTimeTransportTypes, alternates: false),
            required: ["source", "destination"]),
        annotations: readsFromApple, effect: .read, on: "travel time")

    private static let appearance = names(
        MapKitNames.appearances.map(\.name),
        "How the map is drawn.")

    private static let preferredConfiguration = object(
        properties: [
            "type": names(MapKitNames.configurations, "The kind of map."),
            "elevationStyle": names(MapKitNames.elevationStyles.map(\.name), "How terrain is drawn."),
            "emphasisStyle": names(
                MapKitNames.emphasisStyles.map(\.name), "How strongly the map is emphasised."),
            "showsTraffic": boolean("Whether traffic is drawn."),
            "pointOfInterestFilter": pointOfInterestFilter,
        ], required: ["type"], description: "How the map is configured.")

    static let snapshotMap = Tool(
        name: snapshotMapName,
        title: "Snapshot a map",
        description: "Draws a map image of a region or a camera view.",
        inputSchema: object(properties: [
            "region": region("The area to draw."),
            "camera": camera,
            "preferredConfiguration": preferredConfiguration,
            "size": size,
            "appearance": appearance,
        ]),
        annotations: readsFromApple, effect: .read, on: "map image")

    static let snapshotLookAround = Tool(
        name: snapshotLookAroundName,
        title: "Snapshot Look Around",
        description: "Draws a street-level Look Around image of a coordinate or a map item.",
        inputSchema: object(properties: [
            "coordinate": coordinate("Where to look."),
            "identifier": string("A map item identifier to look at."),
            "size": size,
            "pointOfInterestFilter": pointOfInterestFilter,
        ]),
        annotations: readsFromApple, effect: .read, on: "Look Around image")

    static let openInMaps = Tool(
        name: openInMapsName,
        title: "Open places in Maps",
        description: "Shows places or directions in the Maps app on this Mac.",
        inputSchema: object(
            properties: [
                "mapItems": [
                    "type": "array", "items": place, "minItems": 1, "maxItems": .int(Configuration.mostOpenedMapItems),
                    "description": "The places to show.",
                ],
                "directionsMode": names(
                    MapKitNames.directionsModes.map(\.name), "Show directions instead of the places."),
                "mapType": names(MapKitNames.mapTypes.map(\.name), "How the map is drawn."),
                "showsTraffic": boolean("Whether Maps shows traffic."),
                "mapCenter": coordinate("The middle of the view."),
                "mapSpan": span,
                "camera": camera,
            ], required: ["mapItems"]),
        annotations: Tool.Annotations(
            readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: true),
        effect: .update, on: "Maps window",
        unconfirmedBecause: "It only changes what the Maps window shows, which the person can change or close, and sends nothing that the read tools do not send.")
}
