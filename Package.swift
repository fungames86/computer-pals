// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StickDesk",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "StickDesk", targets: ["StickDesk"]),
    ],
    targets: [
        .target(
            name: "StickDeskCore",
            path: "Sources/StickDeskCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "StickDesk",
            dependencies: ["StickDeskCore"],
            path: "Sources/StickDesk",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "StickDeskCoreTests",
            dependencies: ["StickDeskCore"],
            path: "Tests/StickDeskCoreTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
