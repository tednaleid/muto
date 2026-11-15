// swift-tools-version: 6.2
// ABOUTME: SwiftPM manifest for Muto's library targets and the muto CLI.
// ABOUTME: The app is built separately from project.yml and consumes this package.

import PackageDescription

let package = Package(
    name: "Muto",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "MutoCore", targets: ["MutoCore"]),
        .executable(name: "muto", targets: ["muto"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0")
    ],
    targets: [
        .target(name: "MutoCore"),
        .executableTarget(
            name: "muto",
            dependencies: [
                "MutoCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ]
        ),
        .testTarget(name: "MutoCoreTests", dependencies: ["MutoCore"])
    ],
    swiftLanguageModes: [.v6]
)
