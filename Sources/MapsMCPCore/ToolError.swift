import Foundation

public enum ToolError: Error, Equatable {
    case missingArgument(String)
    case badArgument(name: String, reason: String)
    case unknownTool(String)
    case unknownArgument(name: String, tool: String, taken: [String])
    case badDate(argument: String, value: String)
    case nonexistentDate(argument: String, value: String)
    case mapItemNotFound
    case directionsNotFound
    case routeIndexOutOfRange(index: Int, count: Int)
    case mapKit(code: String, detail: String)
    case imageNotRendered
    case timedOut(seconds: Int)
    case openTimedOut(seconds: Int)

    public var message: String {
        switch self {
        case .missingArgument(let name):
            return "Missing required argument '\(ToolStandard.echo(name))'."

        case .badArgument(let name, let reason):
            return "Argument '\(ToolStandard.echo(name))' is not valid: \(reason)"

        case .unknownTool(let name):
            return "'\(ToolStandard.echo(name))' is not a tool of this server."

        case .unknownArgument(let name, let tool, let taken):
            let list = taken.isEmpty ? "It takes no arguments." : "It takes: \(taken.joined(separator: ", "))."
            return "'\(ToolStandard.echo(name))' is not an argument of \(tool). \(list)"

        case .badDate(let argument, let value):
            return """
                Argument '\(argument)' is not an ISO 8601 date this server accepts: \
                '\(ToolStandard.echo(value))'

                Use one of:
                \(DateParsing.acceptedForms)
                """

        case .nonexistentDate(let argument, let value):
            return """
                Argument '\(argument)' names a day or a time that does not exist: '\(ToolStandard.echo(value))'

                Check the day of the month, and that the time is not one the clocks skip when \
                they go forward. Nothing was moved to a nearby date.
                """

        case .mapItemNotFound:
            return """
                MapKit found no map item for that identifier or place description.

                A map item identifier can change or stop resolving, and several can name one \
                place. Search again with maps_search and use the identifier it returns now.
                """

        case .directionsNotFound:
            return """
                MapKit found no route between the two places for that transportType \
                (MKError.directionsNotFound).

                Try another transportType, or places that are closer to a road or a path. \
                Transit works only in maps_get_travel_time.
                """

        case .routeIndexOutOfRange(let index, let count):
            return """
                routeIndex=\(index) is not a route: MapKit returned \(count) \
                \(count == 1 ? "route" : "routes"), numbered from 0. A route after the first \
                exists only with requestsAlternateRoutes=true.
                """

        case .mapKit(let code, let detail):
            let shown = detail.count > Configuration.failureWidth
                ? String(detail.prefix(Configuration.failureWidth)) + "…" : detail
            return "MapKit returned an error (\(code)): \(shown)\(Self.advice(code))"

        case .imageNotRendered:
            return """
                MapKit answered, but the image it gave could not be drawn into a bitmap of the \
                size asked for, or came out blank.

                Call again; a smaller size may help.
                """

        case .timedOut(let seconds):
            return """
                The call did not finish within \(seconds) seconds and was abandoned.

                MapKit may be waiting on the network or on Apple's servers. The request was a \
                read, so calling again is safe, but not at once: MapKit throttles frequent \
                requests.
                """

        case .openTimedOut(let seconds):
            return """
                The call did not finish within \(seconds) seconds and was abandoned.

                Maps may already be showing the places: look at the screen before calling again.
                """
        }
    }

    static func advice(_ code: String) -> String {
        switch code {
        case "loadingThrottled":
            return """

                MapKit limits how often a process may ask, and publishes no figure. Wait a \
                minute before the next call, and ask for less.
                """
        case "serverFailure":
            return """

                Apple's maps service did not answer. Maps queries leave this Mac, so check \
                the network and call again.
                """
        default:
            return ""
        }
    }
}
