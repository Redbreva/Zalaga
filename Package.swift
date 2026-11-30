// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Zalaga",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "ZalagaCore", targets: ["ZalagaCore"]),
        .executable(name: "ZalagaApp", targets: ["ZalagaApp"])
    ],
    targets: [
        .target(
            name: "ZalagaCore",
            path: "Sources/ZalagaCore"
        ),
        .executableTarget(
            name: "ZalagaApp",
            dependencies: ["ZalagaCore"],
            path: "Sources/ZalagaApp",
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
            name: "ZalagaCoreTests",
            dependencies: ["ZalagaCore"],
            path: "Tests/ZalagaCoreTests"
        )
    ]
)
