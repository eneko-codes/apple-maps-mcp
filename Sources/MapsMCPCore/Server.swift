import Foundation

public enum MapsMCPServer {

    public static let name = "apple-maps-mcp"
    public static let version = "1.0.0"

    public static let instructions = """
        Access to Apple Maps through MapKit, with MapKit's own names: place search and completion, geocoding, directions and travel times, and map and Look Around images. Each tool's description holds what it needs.

        QUERIES LEAVE THIS MAC. Every tool but maps_status sends what it is asked about (queries, addresses, coordinates, identifiers) to Apple's maps servers. Ask for what is needed and nothing more. MapKit throttles frequent requests and publishes no limit: make few requests, and wait when it says so.

        Coordinates are latitude, then longitude, in degrees; distances are metres and times seconds. A place in a route or an image is a map item identifier, as maps_search, maps_search_points_of_interest, maps_geocode, maps_reverse_geocode or maps_get_map_item return it, or a coordinate. Identifiers can change or stop resolving: search again rather than reuse an old one.

        Every result says in its first lines what it left out and the exact argument that returns the rest. An argument a tool does not list is refused, and a quantity outside its range is moved and reported. A call not finished after \(Configuration.callTimeout.components.seconds) seconds is abandoned with an error.

        MapKit gives no opening hours, no reviews, no transit itinerary and no user location. maps_open_in_maps opens the Maps app on this Mac, visible to whoever is at the screen.
        """

    public static func run(service: any MapService) async {
        Diagnostics.started(version: version)
        await serveStandardStreams(
            handler: handler(tools: MapTools(service: service), log: CallLog(server: name).append))
    }

    public static func handler(tools: MapTools, log: @escaping @Sendable (String) -> Void) -> MCPHandler {
        MCPHandler(
            name: name, version: version, instructions: instructions,
            catalog: ToolCatalog.all(), tools: tools, log: log)
    }
}
