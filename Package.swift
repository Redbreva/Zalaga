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
    dependencies: [
        .package(url: "https://github.com/Redbreva/BBCGameKit.git", from: "1.1.1")
    ],
    targets: [
        .target(
            name: "ZalagaCore",
            dependencies: [.product(name: "BBCHighScores", package: "BBCGameKit")],
            path: "Sources/ZalagaCore"
        ),
        .executableTarget(
            name: "ZalagaApp",
            dependencies: [
                "ZalagaCore",
                .product(name: "BBCController", package: "BBCGameKit"),
                .product(name: "BBCFrame", package: "BBCGameKit"),
                .product(name: "BBCAppShell", package: "BBCGameKit")
            ],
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
