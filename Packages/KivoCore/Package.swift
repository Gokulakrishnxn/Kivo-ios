// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KivoCore",
    platforms: [
        .iOS(.v18),
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "KivoCore",
            targets: ["KivoCore"]
        )
    ],
    targets: [
        .target(
            name: "KivoCore",
            path: "Sources/KivoCore",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "KivoCoreTests",
            dependencies: ["KivoCore"],
            path: "Tests/KivoCoreTests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
