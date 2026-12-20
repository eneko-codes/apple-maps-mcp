import Foundation

public enum MapsMCPServer {

    public static let name = "apple-maps-mcp"
    public static let version = "2.0.0"

    public static func run(service: any MapService) async {
        Diagnostics.started(version: version)
        await serveStandardStreams(
            handler: handler(tools: MapTools(service: service), log: CallLog(server: name).append))
    }

    public static func handler(tools: MapTools, log: @escaping @Sendable (String) -> Void) -> MCPHandler {
        MCPHandler(
            name: name, version: version,
            catalog: ToolCatalog.all(), tools: tools, log: log)
    }
}
