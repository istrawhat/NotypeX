// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Echo",
    platforms: [.macOS(.v26)],
    dependencies: [
        // Parakeet (NVIDIA) on the Neural Engine, for English.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.3"),
    ],
    targets: [
        .executableTarget(
            name: "Echo",
            dependencies: [
                .product(name: "FluidAudio", package: "FluidAudio"),
            ],
            path: "Sources/Echo",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
