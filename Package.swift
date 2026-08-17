// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "WacomPrecisionMapping",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "wacom-map",
            targets: ["WacomMap"]
        )
    ],
    targets: [
        .target(
            name: "WacomMapCore"
        ),
        .executableTarget(
            name: "WacomMap",
            dependencies: ["WacomMapCore"]
        ),
        .testTarget(
            name: "WacomMapTests",
            dependencies: ["WacomMapCore"]
        )
    ]
)
