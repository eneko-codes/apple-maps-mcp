import MapKit

enum MapKitNames {
    static let pointOfInterestCategories: [(name: String, value: MKPointOfInterestCategory)] = {
        guard #available(macOS 27.0, *) else { return categoriesBeforeMacOS27 }
        return categoriesBeforeMacOS27 + [
            ("airportTerminal", .airportTerminal),
            ("automotiveDealership", .automotiveDealership),
            ("commercialVehicleDealership", .commercialVehicleDealership),
            ("informationBooth", .informationBooth),
            ("motorbikeDealership", .motorbikeDealership),
            ("picnicArea", .picnicArea),
            ("rangerStation", .rangerStation),
            ("restArea", .restArea),
            ("scenicView", .scenicView),
            ("ticketOffice", .ticketOffice),
            ("visitorCenter", .visitorCenter),
        ]
    }()

    private static let categoriesBeforeMacOS27: [(name: String, value: MKPointOfInterestCategory)] = [
        ("animalService", .animalService),
        ("airport", .airport),
        ("amusementPark", .amusementPark),
        ("aquarium", .aquarium),
        ("atm", .atm),
        ("automotiveRepair", .automotiveRepair),
        ("bakery", .bakery),
        ("bank", .bank),
        ("baseball", .baseball),
        ("basketball", .basketball),
        ("beach", .beach),
        ("beauty", .beauty),
        ("bowling", .bowling),
        ("brewery", .brewery),
        ("cafe", .cafe),
        ("campground", .campground),
        ("carRental", .carRental),
        ("castle", .castle),
        ("conventionCenter", .conventionCenter),
        ("distillery", .distillery),
        ("evCharger", .evCharger),
        ("fairground", .fairground),
        ("fireStation", .fireStation),
        ("fishing", .fishing),
        ("fitnessCenter", .fitnessCenter),
        ("foodMarket", .foodMarket),
        ("fortress", .fortress),
        ("gasStation", .gasStation),
        ("golf", .golf),
        ("goKart", .goKart),
        ("hiking", .hiking),
        ("hospital", .hospital),
        ("hotel", .hotel),
        ("kayaking", .kayaking),
        ("landmark", .landmark),
        ("laundry", .laundry),
        ("library", .library),
        ("mailbox", .mailbox),
        ("marina", .marina),
        ("miniGolf", .miniGolf),
        ("movieTheater", .movieTheater),
        ("museum", .museum),
        ("musicVenue", .musicVenue),
        ("nationalMonument", .nationalMonument),
        ("nationalPark", .nationalPark),
        ("nightlife", .nightlife),
        ("park", .park),
        ("parking", .parking),
        ("pharmacy", .pharmacy),
        ("planetarium", .planetarium),
        ("police", .police),
        ("postOffice", .postOffice),
        ("publicTransport", .publicTransport),
        ("restaurant", .restaurant),
        ("restroom", .restroom),
        ("rockClimbing", .rockClimbing),
        ("rvPark", .rvPark),
        ("school", .school),
        ("skatePark", .skatePark),
        ("skating", .skating),
        ("skiing", .skiing),
        ("soccer", .soccer),
        ("spa", .spa),
        ("stadium", .stadium),
        ("store", .store),
        ("surfing", .surfing),
        ("swimming", .swimming),
        ("tennis", .tennis),
        ("theater", .theater),
        ("university", .university),
        ("winery", .winery),
        ("volleyball", .volleyball),
        ("zoo", .zoo),
    ]

    static let addressFilterOptions: [(name: String, value: MKAddressFilter.Options)] = [
        ("country", .country),
        ("administrativeArea", .administrativeArea),
        ("subAdministrativeArea", .subAdministrativeArea),
        ("locality", .locality),
        ("subLocality", .subLocality),
        ("postalCode", .postalCode),
    ]

    static let regionPriorities: [(name: String, value: MKLocalSearchRegionPriority)] = [
        ("default", .default), ("required", .required),
    ]

    static let searchResultTypes: [(name: String, value: MKLocalSearch.ResultType)] = [
        ("address", .address), ("pointOfInterest", .pointOfInterest), ("physicalFeature", .physicalFeature),
    ]

    static let completerResultTypes: [(name: String, value: MKLocalSearchCompleter.ResultType)] = [
        ("address", .address), ("pointOfInterest", .pointOfInterest), ("physicalFeature", .physicalFeature),
        ("query", .query),
    ]

    static let routeTransportTypes: [(name: String, value: MKDirectionsTransportType)] = [
        ("automobile", .automobile), ("walking", .walking), ("cycling", .cycling), ("any", .any),
    ]

    static let travelTimeTransportTypes: [(name: String, value: MKDirectionsTransportType)] =
        routeTransportTypes + [("transit", .transit)]

    static let routePreferences: [(name: String, value: MKDirections.RoutePreference)] = [
        ("any", .any), ("avoid", .avoid),
    ]

    static let elevationStyles: [(name: String, value: MKMapConfiguration.ElevationStyle)] = [
        ("flat", .flat), ("realistic", .realistic),
    ]

    static let emphasisStyles: [(name: String, value: MKStandardMapConfiguration.EmphasisStyle)] = [
        ("default", .default), ("muted", .muted),
    ]

    static let configurations = ["standard", "hybrid", "imagery"]

    static let appearances: [(name: String, value: NSAppearance.Name)] = [
        ("aqua", .aqua),
        ("darkAqua", .darkAqua),
        ("accessibilityHighContrastAqua", .accessibilityHighContrastAqua),
        ("accessibilityHighContrastDarkAqua", .accessibilityHighContrastDarkAqua),
    ]

    static let directionsModes: [(name: String, value: String)] = [
        ("default", MKLaunchOptionsDirectionsModeDefault),
        ("driving", MKLaunchOptionsDirectionsModeDriving),
        ("walking", MKLaunchOptionsDirectionsModeWalking),
        ("transit", MKLaunchOptionsDirectionsModeTransit),
        ("cycling", MKLaunchOptionsDirectionsModeCycling),
    ]

    static let mapTypes: [(name: String, value: MKMapType)] = [
        ("standard", .standard), ("satellite", .satellite), ("hybrid", .hybrid),
        ("satelliteFlyover", .satelliteFlyover), ("hybridFlyover", .hybridFlyover),
        ("mutedStandard", .mutedStandard),
    ]

    static let errors: [(name: String, value: MKError.Code)] = [
        ("unknown", .unknown), ("serverFailure", .serverFailure), ("loadingThrottled", .loadingThrottled),
        ("placemarkNotFound", .placemarkNotFound), ("directionsNotFound", .directionsNotFound),
        ("decodingFailed", .decodingFailed),
    ]

    static func value<Element>(_ name: String, in table: [(name: String, value: Element)]) -> Element? {
        table.first { $0.name == name }?.value
    }

    static func name<Element: Equatable>(_ value: Element, in table: [(name: String, value: Element)]) -> String? {
        table.first { $0.value == value }?.name
    }

    static func union<Options: OptionSet>(
        _ names: [String], in table: [(name: String, value: Options)]
    ) -> Options {
        names.compactMap { value($0, in: table) }.reduce(into: Options()) { $0.formUnion($1) }
    }

    static func transportType(_ value: MKDirectionsTransportType) -> String {
        if let name = name(value, in: travelTimeTransportTypes) { return name }
        let parts = travelTimeTransportTypes.filter { $0.name != "any" && value.contains($0.value) }.map(\.name)
        return parts.isEmpty ? "MKDirectionsTransportType(\(value.rawValue))" : parts.joined(separator: ", ")
    }
}
