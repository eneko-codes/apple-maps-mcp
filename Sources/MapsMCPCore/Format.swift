import Foundation

public struct Format: Sendable {
    let calendar: Calendar

    public init(calendar: Calendar) {
        self.calendar = calendar
    }

    static func json(_ value: Value) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value), let text = String(data: data, encoding: .utf8)
        else { return "null" }
        return text
    }

    func date(_ date: Date) -> Value {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = calendar.timeZone
        return .string(formatter.string(from: date))
    }

    static func text(_ text: String?) -> Value { text.map(Value.string) ?? .null }

    static func value(_ coordinate: Coordinate) -> Value {
        ["latitude": .double(coordinate.latitude), "longitude": .double(coordinate.longitude)]
    }

    static func value(_ region: Region?) -> Value {
        guard let region else { return .null }
        return [
            "center": value(region.center),
            "span": [
                "latitudeDelta": .double(region.span.latitudeDelta),
                "longitudeDelta": .double(region.span.longitudeDelta),
            ],
        ]
    }

    static func value(_ camera: Camera) -> Value {
        [
            "centerCoordinate": value(camera.centerCoordinate),
            "centerCoordinateDistance": .double(camera.centerCoordinateDistance),
            "pitch": .double(camera.pitch), "heading": .double(camera.heading),
        ]
    }

    static func value(_ view: MapView) -> (key: String, value: Value) {
        switch view {
        case .region(let region): ("region", value(region))
        case .camera(let camera): ("camera", value(camera))
        }
    }

    static func value(_ size: ImageSize) -> Value {
        ["width": .int(size.width), "height": .int(size.height)]
    }

    static func value(_ item: MapItemRecord) -> Value {
        let address: Value =
            item.address.map {
                ["fullAddress": .string($0.fullAddress), "shortAddress": text($0.shortAddress)]
            } ?? .null
        let representations: Value =
            item.addressRepresentations.map {
                [
                    "cityName": text($0.cityName), "cityWithContext": text($0.cityWithContext),
                    "regionName": text($0.regionName), "region": text($0.region),
                ]
            } ?? .null
        return [
            "identifier": text(item.identifier),
            "alternateIdentifiers": .array(item.alternateIdentifiers.map(Value.string)),
            "name": text(item.name), "location": value(item.location), "address": address,
            "addressRepresentations": representations, "phoneNumber": text(item.phoneNumber),
            "url": text(item.url), "timeZone": text(item.timeZone),
            "pointOfInterestCategory": text(item.pointOfInterestCategory),
        ]
    }

    static func value(_ range: CompletionRecord.HighlightRange) -> Value {
        ["location": .int(range.location), "length": .int(range.length)]
    }

    static func value(_ completion: CompletionRecord) -> Value {
        [
            "title": .string(completion.title), "subtitle": .string(completion.subtitle),
            "titleHighlightRanges": .array(completion.titleHighlightRanges.map { value($0) }),
            "subtitleHighlightRanges": .array(completion.subtitleHighlightRanges.map { value($0) }),
        ]
    }

    static func value(_ step: RouteRecord.Step) -> Value {
        [
            "instructions": .string(step.instructions), "notice": text(step.notice),
            "distance": .double(step.distance), "transportType": .string(step.transportType),
        ]
    }

    static func value(_ route: RouteRecord, index: Int, steps: [RouteRecord.Step]) -> Value {
        [
            "index": .int(index), "name": .string(route.name), "distance": .double(route.distance),
            "expectedTravelTime": .double(route.expectedTravelTime),
            "transportType": .string(route.transportType), "hasTolls": .bool(route.hasTolls),
            "hasHighways": .bool(route.hasHighways),
            "advisoryNotices": .array(route.advisoryNotices.map(Value.string)),
            "steps": .array(steps.map { value($0) }),
        ]
    }

    static func value(_ journey: Journey) -> Value {
        ["source": value(journey.source), "destination": value(journey.destination)]
    }

    static func object(_ item: MapItemRecord) -> TouchedObject? {
        let town = item.addressRepresentations?.cityName.flatMap { $0.isEmpty ? nil : $0 }
        let name = item.name.flatMap { $0.isEmpty ? nil : $0 }
        let shown: String
        switch (name, town) {
        case (let name?, let town?): shown = "\(name), \(town)"
        case (let name?, nil): shown = name
        case (nil, let town?) where item.address != nil: shown = "an address in \(town)"
        default: return nil
        }
        return TouchedObject(name: shown, identifier: item.identifier)
    }

    func value(_ record: TravelTimeRecord) -> Value {
        [
            "source": Self.value(record.journey.source), "destination": Self.value(record.journey.destination),
            "expectedTravelTime": .double(record.expectedTravelTime), "distance": .double(record.distance),
            "expectedDepartureDate": date(record.expectedDepartureDate),
            "expectedArrivalDate": date(record.expectedArrivalDate),
            "transportType": .string(record.transportType),
        ]
    }
}
