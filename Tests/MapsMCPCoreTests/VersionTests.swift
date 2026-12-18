import Foundation
import Testing

@testable import MapsMCPCore

@Suite("Version agreement")
struct VersionTests {

    private static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func manifest() throws -> [String: Any] {
        let data = try Data(contentsOf: Self.repositoryRoot.appending(path: "extension/manifest.json"))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test("The manifest, the server constant and Info.plist carry the same version")
    func versionsAgree() throws {
        let plist = try infoPlist()
        #expect(try manifest()["version"] as? String == MapsMCPServer.version)
        #expect(plist["CFBundleShortVersionString"] as? String == MapsMCPServer.version)
    }

    @Test("The manifest lists exactly the tools the server offers")
    func manifestListsEveryTool() throws {
        let listed = try #require(try manifest()["tools"] as? [[String: Any]])
        let names = listed.compactMap { $0["name"] as? String }
        #expect(names == ToolCatalog.all().map(\.name))
        for tool in listed {
            #expect((tool["description"] as? String)?.isEmpty == false)
        }
    }

    @Test("The manifest states the sizes the server enforces")
    func manifestStatesTheSizes() throws {
        let description = try #require(try manifest()["long_description"] as? String)
        #expect(description.contains("\(Configuration.imageSideRange.upperBound) pixels a side"))
        #expect(description.contains("Your queries leave this Mac"))
        #expect(description.contains("after \(Configuration.callTimeout.components.seconds) seconds"))
    }

    private func infoPlist() throws -> [String: Any] {
        let data = try Data(contentsOf: Self.repositoryRoot.appending(path: "Resources/Info.plist"))
        return try #require(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test("The bundle identifier matches the one pack.sh signs with")
    func bundleIdentifierIsPinned() throws {
        let plist = try infoPlist()
        #expect(plist["CFBundleIdentifier"] as? String == "codes.eneko.\(MapsMCPServer.name)")
        #expect(plist["CFBundleName"] as? String == MapsMCPServer.name)
        let script = try String(
            contentsOf: Self.repositoryRoot.appending(path: "scripts/pack.sh"), encoding: .utf8)
        #expect(script.contains("IDENTIFIER=\"codes.eneko.$NAME\""))
        #expect(script.contains("NAME=\"\(MapsMCPServer.name)\""))
    }

    @Test("pack.sh checks the embedded Info.plist survived linking and signing")
    func packChecksThePlist() throws {
        let script = try String(
            contentsOf: Self.repositoryRoot.appending(path: "scripts/pack.sh"), encoding: .utf8)
        #expect(script.contains("grep -q \"$IDENTIFIER\""))
    }

    @Test("Every text says that queries leave this Mac")
    func networkIsStated() throws {
        #expect(MapsMCPServer.instructions.contains("QUERIES LEAVE THIS MAC"))
        let readme = try String(
            contentsOf: Self.repositoryRoot.appending(path: "README.md"), encoding: .utf8)
        #expect(readme.contains("leave this Mac"))
        for tool in ToolCatalog.all() where tool.name != ToolCatalog.statusName {
            #expect(tool.description?.contains("Apple's maps servers") == true, "\(tool.name)")
        }
    }

    @Test("The sandbox is on, and the only folder granted is the log folder")
    func entitlements() throws {
        let data = try Data(contentsOf: Self.repositoryRoot.appending(path: "Resources/entitlements.plist"))
        let plist = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(
            Set(plist.keys) == [
                "com.apple.security.app-sandbox",
                "com.apple.security.temporary-exception.files.home-relative-path.read-write",
            ])
        #expect(plist["com.apple.security.app-sandbox"] as? Bool == true)
        #expect(
            plist["com.apple.security.temporary-exception.files.home-relative-path.read-write"] as? [String]
                == ["/Library/Logs/codes.eneko.mcp/"])
    }

    @Test("Package.swift requires macOS 27.0")
    func minimumSystem() throws {
        let package = try String(
            contentsOf: Self.repositoryRoot.appending(path: "Package.swift"), encoding: .utf8)
        #expect(package.contains(".macOS(\"27.0\")"))
    }

    @Test("The manifest has no user setting and passes the server no argument")
    func noUserConfig() throws {
        let manifest = try manifest()
        #expect(manifest["user_config"] == nil)
        let server = try #require(manifest["server"] as? [String: Any])
        let configuration = try #require(server["mcp_config"] as? [String: Any])
        #expect((configuration["args"] as? [String])?.isEmpty == true)
    }

    @Test("The package declares no third-party dependency")
    func noDependencies() throws {
        let package = try String(
            contentsOf: Self.repositoryRoot.appending(path: "Package.swift"), encoding: .utf8)
        #expect(!package.contains(".package("), "Package.swift declares a dependency")
        #expect(!package.contains(".product("))
    }
}
