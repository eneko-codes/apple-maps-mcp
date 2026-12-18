import Foundation

public final class Arguments {
    private let values: [String: Value]
    private let calendar: Calendar

    public private(set) var notices: [String] = []

    public init(_ values: [String: Value]?, calendar: Calendar) {
        self.values = values ?? [:]
        self.calendar = calendar
    }

    private func given(_ name: String) -> Value? {
        guard let raw = values[name], !raw.isNull else { return nil }
        return raw
    }

    private static func text(_ raw: Value, _ path: String) throws -> String {
        guard let text = raw.stringValue else {
            throw ToolError.badArgument(name: path, reason: "text was expected")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func fields(_ raw: Value, _ path: String, allowed: [String]?) throws -> [String: Value] {
        guard let object = raw.objectValue else {
            throw ToolError.badArgument(name: path, reason: "an object was expected")
        }
        if let allowed, let stray = object.keys.sorted().first(where: { !allowed.contains($0) }) {
            throw ToolError.badArgument(
                name: path,
                reason: "'\(ToolStandard.echo(stray))' is not a member. It takes: \(allowed.joined(separator: ", ")).")
        }
        return object
    }

    private static func present(_ object: [String: Value], _ key: String) -> Value? {
        guard let raw = object[key], !raw.isNull else { return nil }
        return raw
    }

    private static func required(_ object: [String: Value], _ key: String, _ path: String) throws -> Value {
        guard let raw = present(object, key) else { throw ToolError.missingArgument("\(path).\(key)") }
        return raw
    }

    public func requiredString(_ name: String) throws -> String {
        guard let raw = given(name) else { throw ToolError.missingArgument(name) }
        let trimmed = try Self.text(raw, name)
        guard !trimmed.isEmpty else {
            throw ToolError.badArgument(name: name, reason: "it is empty")
        }
        return trimmed
    }

    public func optionalString(_ name: String) throws -> String? {
        guard let raw = given(name) else { return nil }
        let trimmed = try Self.text(raw, name)
        return trimmed.isEmpty ? nil : trimmed
    }

    public func bool(_ name: String) throws -> Bool? {
        guard let raw = given(name) else { return nil }
        guard let flag = raw.boolValue else {
            throw ToolError.badArgument(name: name, reason: "true or false was expected")
        }
        return flag
    }

    public func int(_ name: String, default fallback: Int, in range: ClosedRange<Int>) throws -> Int {
        guard let raw = given(name) else { return fallback }
        return try quantity(raw, name, in: range)
    }

    private func quantity(_ raw: Value, _ path: String, in range: ClosedRange<Int>) throws -> Int {
        guard let number = raw.intValue else {
            throw ToolError.badArgument(name: path, reason: "a whole number was expected")
        }
        return ToolStandard.clamp(number, to: range, argument: path, notices: &notices)
    }

    public func index(_ name: String) throws -> Int {
        guard let raw = given(name) else { return 0 }
        guard let number = raw.intValue, number >= 0 else {
            throw ToolError.badArgument(name: name, reason: "a whole number from 0 was expected")
        }
        return number
    }

    public func page(defaultLimit: Int, limits: ClosedRange<Int>) throws -> (limit: Int, offset: Int) {
        (
            try int("limit", default: defaultLimit, in: limits),
            try int("offset", default: 0, in: Configuration.offsetRange)
        )
    }

    public func optionalName(_ name: String, in names: [String]) throws -> String? {
        guard let text = try optionalString(name) else { return nil }
        return try Self.member(text, of: names, argument: name)
    }

    static func member(_ text: String, of names: [String], argument: String) throws -> String {
        guard names.contains(text) else {
            throw ToolError.badArgument(
                name: argument,
                reason: "\"\(ToolStandard.echo(text))\" is not one of \(names.joined(separator: ", "))")
        }
        return text
    }

    public func optionalNames(_ name: String, in names: [String]) throws -> [String]? {
        guard let raw = given(name) else { return nil }
        let list = try Self.names(raw, name, in: names)
        guard !list.isEmpty else {
            throw ToolError.badArgument(name: name, reason: "it is empty; leave it out to take the default")
        }
        return list
    }

    private static func names(_ raw: Value, _ path: String, in names: [String]) throws -> [String] {
        guard let entries = raw.arrayValue, entries.allSatisfy({ $0.stringValue != nil }) else {
            throw ToolError.badArgument(name: path, reason: "an array of text was expected")
        }
        var seen: [String] = []
        for entry in entries.compactMap(\.stringValue) {
            let member = try member(entry.trimmingCharacters(in: .whitespacesAndNewlines), of: names, argument: path)
            if !seen.contains(member) { seen.append(member) }
        }
        return seen
    }

    public func optionalDate(_ name: String) throws -> Date? {
        guard let raw = try optionalString(name) else { return nil }
        return try DateParsing.parse(raw, argument: name, calendar: calendar)
    }

    private static func number(_ raw: Value, _ path: String, in range: ClosedRange<Double>) throws -> Double {
        guard let number = raw.doubleValue, number.isFinite else {
            throw ToolError.badArgument(name: path, reason: "a number was expected")
        }
        guard range.contains(number) else {
            throw ToolError.badArgument(
                name: path, reason: "\(number) is outside \(range.lowerBound) to \(range.upperBound)")
        }
        return number
    }

    private static func coordinate(_ raw: Value, _ path: String) throws -> Coordinate {
        let object = try fields(raw, path, allowed: ["latitude", "longitude"])
        return Coordinate(
            latitude: try number(
                try required(object, "latitude", path), "\(path).latitude", in: Configuration.latitudeRange),
            longitude: try number(
                try required(object, "longitude", path), "\(path).longitude", in: Configuration.longitudeRange))
    }

    public func requiredCoordinate(_ name: String) throws -> Coordinate {
        guard let raw = given(name) else { throw ToolError.missingArgument(name) }
        return try Self.coordinate(raw, name)
    }

    public func optionalCoordinate(_ name: String) throws -> Coordinate? {
        guard let raw = given(name) else { return nil }
        return try Self.coordinate(raw, name)
    }

    private static func span(_ raw: Value, _ path: String) throws -> Span {
        let object = try fields(raw, path, allowed: ["latitudeDelta", "longitudeDelta"])
        return Span(
            latitudeDelta: try number(
                try required(object, "latitudeDelta", path), "\(path).latitudeDelta",
                in: Configuration.smallestDelta...Configuration.greatestLatitudeDelta),
            longitudeDelta: try number(
                try required(object, "longitudeDelta", path), "\(path).longitudeDelta",
                in: Configuration.smallestDelta...Configuration.greatestLongitudeDelta))
    }

    private static func region(_ raw: Value, _ path: String) throws -> Region {
        let object = try fields(raw, path, allowed: ["center", "span"])
        let region = Region(
            center: try coordinate(try required(object, "center", path), "\(path).center"),
            span: try span(try required(object, "span", path), "\(path).span"))
        try reachesPoles(region, path)
        return region
    }

    private static func reachesPoles(_ region: Region, _ path: String) throws {
        let half = region.span.latitudeDelta / 2
        guard Configuration.latitudeRange.contains(region.center.latitude - half),
            Configuration.latitudeRange.contains(region.center.latitude + half)
        else {
            throw ToolError.badArgument(
                name: path,
                reason: "center.latitude ± latitudeDelta / 2 must stay between -90 and 90: MapKit refuses a region past a pole")
        }
    }

    public func optionalRegion(_ name: String) throws -> Region? {
        guard let raw = given(name) else { return nil }
        return try Self.region(raw, name)
    }

    private static func camera(_ raw: Value, _ path: String) throws -> Camera {
        let object = try fields(
            raw, path, allowed: ["centerCoordinate", "centerCoordinateDistance", "pitch", "heading"])
        func optional(_ key: String, in range: ClosedRange<Double>) throws -> Double {
            guard let value = present(object, key) else { return 0 }
            return try number(value, "\(path).\(key)", in: range)
        }
        return Camera(
            centerCoordinate: try coordinate(try required(object, "centerCoordinate", path), "\(path).centerCoordinate"),
            centerCoordinateDistance: try number(
                try required(object, "centerCoordinateDistance", path), "\(path).centerCoordinateDistance",
                in: Configuration.cameraDistanceRange),
            pitch: try optional("pitch", in: Configuration.pitchRange),
            heading: try optional("heading", in: Configuration.headingRange))
    }

    public func optionalCamera(_ name: String) throws -> Camera? {
        guard let raw = given(name) else { return nil }
        return try Self.camera(raw, name)
    }

    public func view(regionName: String = "region", cameraName: String = "camera") throws -> MapView? {
        let region = try optionalRegion(regionName)
        let camera = try optionalCamera(cameraName)
        switch (region, camera) {
        case (let region?, nil): return .region(region)
        case (nil, let camera?): return .camera(camera)
        case (nil, nil): return nil
        case (.some, .some):
            throw ToolError.badArgument(
                name: cameraName, reason: "pass \(regionName) or \(cameraName), not both: MapKit leaves both undefined")
        }
    }

    public func launchView() throws -> MapView? {
        let center = try optionalCoordinate("mapCenter")
        let span = try given("mapSpan").map { try Self.span($0, "mapSpan") }
        let camera = try optionalCamera("camera")
        switch (center, span, camera) {
        case (let center?, let span?, nil):
            let region = Region(center: center, span: span)
            try Self.reachesPoles(region, "mapSpan")
            return .region(region)
        case (nil, nil, let camera?): return .camera(camera)
        case (nil, nil, nil): return nil
        case (.some, .some, .some):
            throw ToolError.badArgument(
                name: "camera", reason: "pass mapCenter with mapSpan, or camera, not both: MapKit leaves both undefined")
        default:
            throw ToolError.badArgument(name: "mapCenter", reason: "mapCenter and mapSpan go together, and without camera")
        }
    }

    public func radius() throws -> Double? {
        guard let raw = given("radius") else { return nil }
        guard let asked = raw.doubleValue, asked.isFinite else {
            throw ToolError.badArgument(name: "radius", reason: "a number of metres was expected")
        }
        let range = Configuration.radiusRange
        let used = min(max(asked, range.lowerBound), range.upperBound)
        if used != asked {
            notices.append(Notice.adjusted(argument: "radius", asked: asked, range: range, used: used))
        }
        return used
    }

    public func size() throws -> ImageSize {
        guard let raw = given("size") else {
            return ImageSize(width: Configuration.defaultImageWidth, height: Configuration.defaultImageHeight)
        }
        let object = try Self.fields(raw, "size", allowed: ["width", "height"])
        func side(_ key: String, default fallback: Int) throws -> Int {
            guard let value = Self.present(object, key) else { return fallback }
            return try quantity(value, "size.\(key)", in: Configuration.imageSideRange)
        }
        return ImageSize(
            width: try side("width", default: Configuration.defaultImageWidth),
            height: try side("height", default: Configuration.defaultImageHeight))
    }

    private static func place(_ raw: Value, _ path: String) throws -> Place {
        let object = try fields(raw, path, allowed: ["identifier", "location"])
        switch (present(object, "identifier"), present(object, "location")) {
        case (let identifier?, nil):
            let text = try text(identifier, "\(path).identifier")
            guard !text.isEmpty else {
                throw ToolError.badArgument(name: "\(path).identifier", reason: "it is empty")
            }
            return .identifier(text)
        case (nil, let location?):
            return .location(try coordinate(location, "\(path).location"))
        default:
            throw ToolError.badArgument(name: path, reason: "pass exactly one of identifier and location")
        }
    }

    public func requiredPlace(_ name: String) throws -> Place {
        guard let raw = given(name) else { throw ToolError.missingArgument(name) }
        return try Self.place(raw, name)
    }

    public func places(_ name: String, in range: ClosedRange<Int>) throws -> [Place] {
        guard let raw = given(name) else { throw ToolError.missingArgument(name) }
        guard let entries = raw.arrayValue else {
            throw ToolError.badArgument(name: name, reason: "an array of places was expected")
        }
        guard range.contains(entries.count) else {
            throw ToolError.badArgument(
                name: name, reason: "\(entries.count) places were given; pass \(range.lowerBound) to \(range.upperBound)")
        }
        return try entries.enumerated().map { try Self.place($0.element, "\(name)[\($0.offset)]") }
    }

    public func placeDescription(_ name: String) throws -> PlaceDescription? {
        guard let raw = given(name) else { return nil }
        let object = try Self.fields(
            raw, name, allowed: ["address", "coordinate", "commonName", "serviceIdentifiers"])
        let address = try Self.present(object, "address").map { try Self.text($0, "\(name).address") }
        let coordinate = try Self.present(object, "coordinate").map { try Self.coordinate($0, "\(name).coordinate") }
        let commonName = try Self.present(object, "commonName").map { try Self.text($0, "\(name).commonName") }
        var identifiers: [String: String] = [:]
        if let raw = Self.present(object, "serviceIdentifiers") {
            let entries = try Self.fields(raw, "\(name).serviceIdentifiers", allowed: nil)
            for (provider, value) in entries {
                let text = try Self.text(value, "\(name).serviceIdentifiers.\(provider)")
                guard !provider.isEmpty, !text.isEmpty else {
                    throw ToolError.badArgument(
                        name: "\(name).serviceIdentifiers", reason: "a provider and its identifier cannot be empty")
                }
                identifiers[provider] = text
            }
        }
        guard address?.isEmpty == false || coordinate != nil else {
            throw ToolError.badArgument(
                name: name,
                reason: """
                    give an address or a coordinate: GeoToolbox's PlaceDescriptor needs at least \
                    one valid representation and stops the process on an empty one
                    """)
        }
        return PlaceDescription(
            address: address?.isEmpty == false ? address : nil, coordinate: coordinate,
            commonName: commonName?.isEmpty == false ? commonName : nil, serviceIdentifiers: identifiers)
    }

    private static func nameFilter(_ raw: Value, _ path: String, names: [String]) throws -> NameFilter {
        let object = try fields(raw, path, allowed: ["including", "excluding"])
        switch (present(object, "including"), present(object, "excluding")) {
        case (let including?, nil):
            return .including(try Self.names(including, "\(path).including", in: names))
        case (nil, let excluding?):
            return .excluding(try Self.names(excluding, "\(path).excluding", in: names))
        default:
            throw ToolError.badArgument(name: path, reason: "pass exactly one of including and excluding")
        }
    }

    public func pointOfInterestFilter(_ name: String = "pointOfInterestFilter") throws -> NameFilter? {
        guard let raw = given(name) else { return nil }
        return try Self.nameFilter(raw, name, names: MapKitNames.pointOfInterestCategories.map(\.name))
    }

    public func addressFilter(_ name: String = "addressFilter") throws -> NameFilter? {
        guard let raw = given(name) else { return nil }
        return try Self.nameFilter(raw, name, names: MapKitNames.addressFilterOptions.map(\.name))
    }

    public func preferredLocale() throws -> String? {
        guard let identifier = try optionalString("preferredLocale") else { return nil }
        guard Locale.availableIdentifiers.contains(Locale.identifier(.icu, from: identifier)) else {
            throw ToolError.badArgument(
                name: "preferredLocale",
                reason: "\"\(ToolStandard.echo(identifier))\" is not a locale identifier such as en_US or es-ES")
        }
        return identifier
    }

    public func mapConfiguration(_ name: String = "preferredConfiguration") throws -> MapConfiguration? {
        guard let raw = given(name) else { return nil }
        let object = try Self.fields(
            raw, name,
            allowed: ["type", "elevationStyle", "emphasisStyle", "showsTraffic", "pointOfInterestFilter"])
        let type = try Self.member(
            try Self.text(try Self.required(object, "type", name), "\(name).type"),
            of: MapKitNames.configurations, argument: "\(name).type")
        func styled(_ key: String, in names: [String]) throws -> String? {
            guard let value = Self.present(object, key) else { return nil }
            return try Self.member(try Self.text(value, "\(name).\(key)"), of: names, argument: "\(name).\(key)")
        }
        let elevationStyle = try styled("elevationStyle", in: MapKitNames.elevationStyles.map(\.name))
        let emphasisStyle = try styled("emphasisStyle", in: MapKitNames.emphasisStyles.map(\.name))
        var showsTraffic = false
        if let value = Self.present(object, "showsTraffic") {
            guard let flag = value.boolValue else {
                throw ToolError.badArgument(name: "\(name).showsTraffic", reason: "true or false was expected")
            }
            showsTraffic = flag
        }
        let filter = try Self.present(object, "pointOfInterestFilter").map {
            try Self.nameFilter(
                $0, "\(name).pointOfInterestFilter", names: MapKitNames.pointOfInterestCategories.map(\.name))
        }
        if type != "standard", emphasisStyle != nil {
            throw ToolError.badArgument(
                name: "\(name).emphasisStyle", reason: "only a standard configuration has an emphasisStyle")
        }
        if type == "imagery", showsTraffic || filter != nil {
            throw ToolError.badArgument(
                name: "\(name).type",
                reason: "an imagery configuration has no traffic and no point of interest filter; use hybrid")
        }
        return MapConfiguration(
            type: type, elevationStyle: elevationStyle, emphasisStyle: emphasisStyle, showsTraffic: showsTraffic,
            pointOfInterestFilter: filter)
    }
}
