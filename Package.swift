// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "apple-maps-mcp",
    platforms: [.macOS("27.0")],
    targets: [
        .target(name: "MapsMCPCore"),
        .executableTarget(
            name: "apple-maps-mcp",
            dependencies: ["MapsMCPCore"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Resources/Info.plist",
                ])
            ]
        ),
        .testTarget(name: "MapsMCPCoreTests", dependencies: ["MapsMCPCore"]),
    ]
)
