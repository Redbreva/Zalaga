// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Swarmfall",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "SwarmfallCore", targets: ["SwarmfallCore"]),
        .executable(name: "SwarmfallApp", targets: ["SwarmfallApp"])
    ],
    targets: [
        .target(
            name: "SwarmfallCore",
            path: "Sources/SwarmfallCore"
        ),
        .executableTarget(
            name: "SwarmfallApp",
            dependencies: ["SwarmfallCore"],
            path: "Sources/SwarmfallApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreHaptics")
            ]
        ),
        .testTarget(
            name: "SwarmfallCoreTests",
            dependencies: ["SwarmfallCore"],
            path: "Tests/SwarmfallCoreTests"
        )
    ]
)
