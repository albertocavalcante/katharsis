// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Katharsis",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "katharsis", targets: ["Katharsis"])
    ],
    targets: [
        .executableTarget(
            name: "Katharsis",
            dependencies: [],
            path: "Sources",
            sources: ["App", "Core", "Config"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreServices"),
                .linkedFramework("DiskArbitration")
            ]
        )
    ]
)
