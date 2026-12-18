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
        integer("Maximum number of \(things) in one page.", range: range, default: defaultValue)
    }

    private static func offset(_ things: String) -> Value {
        integer(
            """
            Number of \(things) to skip. A result that does not hold every one says, in its \
            first lines, the offset to pass for the next page. MapKit does not page, so a repeat of \
            the same request within \(Configuration.responseLifetime.components.seconds / 60) minutes \
            reads this server's copy and asks Apple nothing.
            """, range: Configuration.offsetRange, default: 0)
    }

    private static let identifierSources = "maps_search, maps_search_points_of_interest, maps_geocode, maps_reverse_geocode or maps_get_map_item"

    private static let leavesTheMac = """
        The request goes to Apple's maps servers: what is asked about leaves this Mac.
        """

    private static let coordinateProperties: [String: Value] = [
        "latitude": ["type": "number", "minimum": -90, "maximum": 90, "description": "Degrees north of the equator, −90 to 90."],
        "longitude": ["type": "number", "minimum": -180, "maximum": 180, "description": "Degrees east of the Greenwich meridian, −180 to 180."],
    ]

    private static func coordinate(_ description: String) -> Value {
        object(
            properties: coordinateProperties, required: ["latitude", "longitude"],
            description: "\(description) Latitude, then longitude, in degrees.")
    }

    private static let span = object(
        properties: [
            "latitudeDelta": bounded(
                "Degrees north to south, \(Configuration.smallestDelta) to \(Int(Configuration.greatestLatitudeDelta)).",
                range: Configuration.smallestDelta...Configuration.greatestLatitudeDelta),
            "longitudeDelta": bounded(
                "Degrees west to east, \(Configuration.smallestDelta) to \(Int(Configuration.greatestLongitudeDelta)).",
                range: Configuration.smallestDelta...Configuration.greatestLongitudeDelta),
        ], required: ["latitudeDelta", "longitudeDelta"], description: "MKCoordinateSpan.")

    private static func region(_ description: String) -> Value {
        object(
            properties: ["center": coordinate("The middle of the region."), "span": span],
            required: ["center", "span"], description: "MKCoordinateRegion. \(description)")
    }

    private static let camera = object(
        properties: [
            "centerCoordinate": coordinate("The point the camera looks at."),
            "centerCoordinateDistance": number(
                "Metres from the center, \(Int(Configuration.cameraDistanceRange.lowerBound)) to \(Int(Configuration.cameraDistanceRange.upperBound))."),
            "pitch": number("Degrees, 0 (straight down) to 90; 0 when left out."),
            "heading": number("Degrees clockwise from north, 0 to 360; 0 when left out."),
        ], required: ["centerCoordinate", "centerCoordinateDistance"], description: "MKMapCamera.")

    private static func filter(_ values: [String], noun: String, type: String) -> Value {
        object(
            properties: [
                "including": namesList(values, "Only these \(noun) are kept."),
                "excluding": namesList(values, "All \(noun) but these are kept."),
            ], description: "\(type): pass exactly one of including and excluding.")
    }

    private static let pointOfInterestFilter = filter(
        MapKitNames.pointOfInterestCategories.map(\.name), noun: "categories",
        type: "MKPointOfInterestFilter, by MKPointOfInterestCategory case name")

    private static let addressFilter = filter(
        MapKitNames.addressFilterOptions.map(\.name), noun: "address parts",
        type: "MKAddressFilter, by MKAddressFilter.Options case name")

    private static let regionPriority = names(
        MapKitNames.regionPriorities.map(\.name),
        """
        MKLocalSearchRegionPriority. default treats region as a hint; required drops results \
        outside it and needs a region.
        """)

    private static let preferredLocale = string(
        "The Locale the results are written in, such as en_US or es-ES. Left out: this Mac's.")

    private static func place(_ role: String) -> Value {
        object(
            properties: [
                "identifier": string(
                    "A map item identifier, as \(identifierSources) return it. It is looked up on Apple's servers."),
                "location": coordinate("A coordinate, used as an MKMapItem with that location and no name or address."),
            ], description: "\(role) A place: pass exactly one of identifier and location.")
    }

    private static let place = object(
        properties: [
            "identifier": string(
                "A map item identifier, as \(identifierSources) return it. It is looked up on Apple's servers."),
            "location": coordinate("A coordinate, used as an MKMapItem with that location and no name or address."),
        ], description: "A place: pass exactly one of identifier and location.")

    private static let size = object(
        properties: [
            "width": integer(
                "Pixels.", range: Configuration.imageSideRange, default: Configuration.defaultImageWidth),
            "height": integer(
                "Pixels.", range: Configuration.imageSideRange, default: Configuration.defaultImageHeight),
        ], description: "The size of the image. A side outside its range is moved to the nearest allowed value.")

    private static let mapItemFields = """
        identifier, alternateIdentifiers, name, location (latitude and longitude, degrees), \
        address (fullAddress, shortAddress), addressRepresentations (cityName, cityWithContext, \
        regionName, region), phoneNumber, url, timeZone (an identifier such as Europe/Paris) \
        and pointOfInterestCategory; a property MapKit does not hold is null
        """

    private static let mapItemsStated = "each map item with \(mapItemFields)"

    private static let journeyStated = """
        each a map item with \(mapItemFields); a place given by identifier shows its name and \
        address, and one given by location has name and address null
        """

    private static func itemPage(_ limit: Int) -> String {
        "\(limit) map items to a page, in MapKit's order of relevance"
    }

    private static let readOnly = Tool.Annotations(
        readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)

    private static let readsFromApple = Tool.Annotations(
        readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: true)

    static let status = Tool(
        name: statusName,
        title: "Maps status",
        description: """
            Reports the limits this server keeps to, including MKLocalPointsOfInterestRequest's \
            maxRadius, and that requests leave this Mac. Sends nothing to Apple.

            Returns JSON: maxRadius (metres), requestsLeaveThisMac (true) and limits: mapItemsPerPage, completionsPerPage, stepsPerPage and coordinatesPerPage (rows in a page), imageSideMaximum (pixels), imageBytesMaximum (bytes), mostMapItemsOpenedInMaps, mostMapItemsOpenedWithDirections, keptResponses (how many responses are kept), keptResponseSeconds and callTimeoutSeconds (seconds).
            """,
        inputSchema: object(properties: [:]),
        annotations: readOnly, effect: .read, on: "limit")

    static let search = Tool(
        name: searchName,
        title: "Search for places",
        description: """
            Searches Apple Maps for places with MKLocalSearch and an MKLocalSearch.Request. \
            \(leavesTheMac)

            Returns \(itemPage(Configuration.defaultMapItemLimit)): \(mapItemsStated), and the \
            boundingRegion MapKit chose (center and span, in degrees).
            """,
        inputSchema: object(
            properties: [
                "naturalLanguageQuery": string("What to look for, such as \"Eiffel Tower\" or \"coffee near Sol\". A completion from maps_complete_search is passed as its title."),
                "region": region("A hint about where to look."),
                "regionPriority": regionPriority,
                "resultTypes": namesList(
                    MapKitNames.searchResultTypes.map(\.name),
                    "MKLocalSearch.ResultType values to keep. Left out: MapKit's default."),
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
        description: """
            Suggests completions of a partly typed search with MKLocalSearchCompleter. \
            \(leavesTheMac)

            Returns \(Configuration.defaultCompletionLimit) completions to a page, in MapKit's \
            order: title, subtitle and the highlight ranges (location and length, in \
            characters) of each.

            Waits \(Configuration.completionWait.components.seconds) seconds for the first \
            answer MapKit gives.
            """,
        inputSchema: object(
            properties: [
                "queryFragment": string("The text typed so far."),
                "region": region("A hint about where to look."),
                "regionPriority": regionPriority,
                "resultTypes": namesList(
                    MapKitNames.completerResultTypes.map(\.name),
                    "MKLocalSearchCompleter.ResultType values to keep; query gives query suggestions. Left out: MapKit's default."),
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
        description: """
            Lists points of interest in an area with MKLocalPointsOfInterestRequest and \
            MKLocalSearch. \(leavesTheMac)

            Give an area as center and radius, or as region.

            Returns \(itemPage(Configuration.defaultMapItemLimit)): \(mapItemsStated), and the boundingRegion MapKit chose (center and span, in degrees).
            """,
        inputSchema: object(
            properties: [
                "center": coordinate("The middle of a circle; needs radius."),
                "radius": number(
                    "Metres, \(Int(Configuration.radiusRange.lowerBound)) to \(Int(Configuration.maxRadius)) (MKPointsOfInterestRequestMaxRadius); a larger one is moved to it and the result says so. Needs center."),
                "region": region("An area instead of center and radius."),
                "pointOfInterestFilter": pointOfInterestFilter,
                "limit": limit(
                    "map items", range: Configuration.mapItemLimitRange, default: Configuration.defaultMapItemLimit),
                "offset": offset("map items"),
            ]),
        annotations: readsFromApple, effect: .read, on: "map item")

    static let getMapItem = Tool(
        name: getMapItemName,
        title: "Get a map item",
        description: """
            Resolves one place into a full map item with MKMapItemRequest. \(leavesTheMac)

            Pass an identifier, as \(identifierSources) return it, or a placeDescriptor: GeoToolbox's \
            PlaceDescriptor, which holds an address and/or a coordinate, an optional commonName and \
            serviceIdentifiers (a provider's own id for the place, by provider name).

            Returns one map item: \(mapItemsStated). alternateIdentifiers lists the other identifiers of the same place. MapKit gives no opening hours, reviews or photos, so none is returned.
            """,
        inputSchema: object(properties: [
            "identifier": string("A map item identifier, as \(identifierSources) return it. Not with placeDescriptor."),
            "placeDescriptor": object(
                properties: [
                    "address": string("A postal address as one text, lines separated by newlines or commas."),
                    "coordinate": coordinate("A coordinate."),
                    "commonName": string("The name people use for the place."),
                    "serviceIdentifiers": [
                        "type": "object", "additionalProperties": ["type": "string"],
                        "description": "A map service provider's identifier for the place, keyed by the provider's name.",
                    ],
                ], description: "A PlaceDescriptor: needs an address or a coordinate, or both. Not with identifier."),
        ]),
        annotations: readsFromApple, effect: .read, on: "map item")

    static let geocode = Tool(
        name: geocodeName,
        title: "Geocode an address",
        description: """
            Turns an address into coordinates with MKGeocodingRequest. \(leavesTheMac)

            Returns \(itemPage(Configuration.defaultMapItemLimit)): \(mapItemsStated). region \
            biases the match. An address with no match gives an empty list.
            """,
        inputSchema: object(
            properties: [
                "addressString": string("A postal address as text, such as \"Champ de Mars, 5 Avenue Anatole France, Paris\". A landmark or business name is not an address and gives an empty list."),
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
        description: """
            Turns a coordinate into the places and addresses there with \
            MKReverseGeocodingRequest. \(leavesTheMac)

            Returns \(itemPage(Configuration.defaultMapItemLimit)): \(mapItemsStated).
            """,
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
                "MKDirectionsTransportType. Left out: any. Transit is accepted only by maps_get_travel_time."),
            "departureDate": string(
                "When the trip starts. \(dateHelp) Left out, with arrivalDate also left out: now. Not with arrivalDate."),
            "arrivalDate": string("When the trip should end. \(dateHelp) Not with departureDate."),
            "tollPreference": names(MapKitNames.routePreferences.map(\.name), "MKDirections.RoutePreference for tolls."),
            "highwayPreference": names(
                MapKitNames.routePreferences.map(\.name), "MKDirections.RoutePreference for highways."),
        ]
        if alternates {
            properties["requestsAlternateRoutes"] = boolean(
                "Whether MapKit may return more than one route. Default false.")
        }
        return properties
    }

    static let dateHelp = """
        ISO 8601: 2026-08-12T09:00:00+02:00, 2026-08-12T09:00 (this Mac's time zone) or \
        2026-08-12 (midnight starting that day).
        """

    private static let routeTransportTypes = MapKitNames.routeTransportTypes.map(\.name)
    private static let travelTimeTransportTypes = MapKitNames.travelTimeTransportTypes.map(\.name)

    static let getDirections = Tool(
        name: getDirectionsName,
        title: "Get directions",
        description: """
            Calculates routes between two places with MKDirections.calculate(). \
            \(leavesTheMac)

            Each of source and destination is a place: an identifier, or a location.

            Returns JSON: source and destination (\(journeyStated)), then routes, each with index (from 0), name, distance (metres), expectedTravelTime (seconds), transportType, hasTolls, hasHighways, advisoryNotices and steps (instructions, notice, distance in metres, transportType), \(Configuration.defaultStepLimit) steps of each route to a page. 
            """,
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
        description: """
            Calculates the routes between two places and returns the geometry of one: \
            MKRoute.polyline, read with getCoordinates(_:range:). \(leavesTheMac)

            Returns JSON: source and destination (\(journeyStated)), routeIndex (from 0), routeName, pointCount and \(Configuration.defaultCoordinateLimit) coordinates to a page, in route order, each with latitude and longitude in degrees. A route has thousands of points.
            """,
        inputSchema: {
            var properties = directionsProperties(transportTypes: routeTransportTypes, alternates: true)
            properties["routeIndex"] = [
                "type": "integer", "minimum": 0, "default": 0,
                "description": "Which route of the response, counting from 0: the index maps_get_directions shows for a route with the same arguments. A route after the first exists only with requestsAlternateRoutes=true.",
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
        description: """
            Estimates the time between two places with MKDirections.calculateETA(). \
            \(leavesTheMac)

            Returns JSON: source and destination (\(journeyStated)), expectedTravelTime (seconds), distance (metres), expectedDepartureDate and expectedArrivalDate (ISO 8601 in this Mac's time zone) and transportType. This is the one tool where transportType can be transit; for transit MapKit gives only the estimate, never an itinerary.
            """,
        inputSchema: object(
            properties: directionsProperties(transportTypes: travelTimeTransportTypes, alternates: false),
            required: ["source", "destination"]),
        annotations: readsFromApple, effect: .read, on: "travel time")

    private static let appearance = names(
        MapKitNames.appearances.map(\.name),
        "NSAppearance.Name: how the map is drawn. Left out: this Mac's current appearance.")

    private static let preferredConfiguration = object(
        properties: [
            "type": names(MapKitNames.configurations, "standard (MKStandardMapConfiguration), hybrid (MKHybridMapConfiguration) or imagery (MKImageryMapConfiguration)."),
            "elevationStyle": names(MapKitNames.elevationStyles.map(\.name), "MKMapConfiguration.ElevationStyle. Left out: flat."),
            "emphasisStyle": names(
                MapKitNames.emphasisStyles.map(\.name), "MKStandardMapConfiguration.EmphasisStyle; standard only."),
            "showsTraffic": boolean("Traffic on the map; standard and hybrid only."),
            "pointOfInterestFilter": pointOfInterestFilter,
        ], required: ["type"], description: "MKMapConfiguration. Left out: MapKit's standard configuration.")

    static let snapshotMap = Tool(
        name: snapshotMapName,
        title: "Snapshot a map",
        description: """
            Draws a map image with MKMapSnapshotter. \(leavesTheMac)

            Give the area as region, or as camera (MKMapCamera) for a pitched or turned view. Overlays and annotations are not drawn.

            Returns one JPEG image of at most \(Configuration.imageSideRange.upperBound) pixels a side and \(Configuration.longestImageMegabytes) MB, and a text with JSON: size (width and height, pixels), mimeType and the region (center and span in degrees) or the camera (centerCoordinate in degrees, centerCoordinateDistance in metres, pitch and heading in degrees) drawn. A smaller size than asked is used if the JPEG would exceed the byte limit, and the text says so.
            """,
        inputSchema: object(properties: [
            "region": region("The area to draw. Pass region or camera, not both."),
            "camera": camera,
            "preferredConfiguration": preferredConfiguration,
            "size": size,
            "appearance": appearance,
        ]),
        annotations: readsFromApple, effect: .read, on: "map image")

    static let snapshotLookAround = Tool(
        name: snapshotLookAroundName,
        title: "Snapshot Look Around",
        description: """
            Draws a street-level Look Around image with MKLookAroundSceneRequest and \
            MKLookAroundSnapshotter. \(leavesTheMac)

            Pass a coordinate, or an identifier of a map item. Look Around covers only some places. MKLookAroundScene has no public properties, so nothing more is known about a scene.

            Returns one JPEG image of at most \(Configuration.imageSideRange.upperBound) pixels a side and \(Configuration.longestImageMegabytes) MB and a text with JSON: size (width and height, pixels), mimeType and the place (a map item with \(mapItemFields) when an identifier was given, the coordinate in degrees when one was). Where there is no scene MapKit answers nil, and the result is that text and no image.
            """,
        inputSchema: object(properties: [
            "coordinate": coordinate("Where to look. Pass coordinate or identifier, not both."),
            "identifier": string("A map item identifier, as \(identifierSources) return it. Not with coordinate."),
            "size": size,
            "pointOfInterestFilter": pointOfInterestFilter,
        ]),
        annotations: readsFromApple, effect: .read, on: "Look Around image")

    static let openInMaps = Tool(
        name: openInMapsName,
        title: "Open places in Maps",
        description: """
            Opens the Maps app on this Mac showing places, with \
            MKMapItem.openMaps(with:launchOptions:completionHandler:). It changes what is on \
            screen, so it is visible to whoever is at the Mac. \(leavesTheMac)

            mapItems holds 1 to \(Configuration.mostOpenedMapItems) places. With directionsMode \
            (MKLaunchOptionsDirectionsModeKey) Maps shows directions and takes at most \
            \(Configuration.mostOpenedWithDirections): the first is the start and the second the \
            end, and a single item means directions from the current location. mapType, \
            showsTraffic, and either mapCenter with mapSpan or camera set how Maps shows it.

            Returns a sentence saying how many places Maps was asked to show, then JSON: success (true when Maps accepted the request, false when it did not) and placesShown (each a map item with \(mapItemFields)). Nothing is saved: changing or closing the Maps window undoes it.
            """,
        inputSchema: object(
            properties: [
                "mapItems": [
                    "type": "array", "items": place, "minItems": 1, "maxItems": .int(Configuration.mostOpenedMapItems),
                    "description": "The places to show.",
                ],
                "directionsMode": names(
                    MapKitNames.directionsModes.map(\.name), "MKLaunchOptionsDirectionsMode: show directions instead of the places."),
                "mapType": names(MapKitNames.mapTypes.map(\.name), "MKMapType."),
                "showsTraffic": boolean("Whether Maps shows traffic."),
                "mapCenter": coordinate("The middle of the view; needs mapSpan."),
                "mapSpan": span,
                "camera": camera,
            ], required: ["mapItems"]),
        annotations: Tool.Annotations(
            readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: true),
        effect: .update, on: "Maps window",
        unconfirmedBecause: "It only changes what the Maps window shows, which the person can change or close, and sends nothing that the read tools do not send.")
}
