// swift-tools-version: 6.2
// ABOUTME: SwiftPM manifest for Muto's library targets and the muto CLI.
// ABOUTME: The app is built separately from project.yml and consumes this package.

import PackageDescription

let package = Package(
    name: "Muto",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "MutoCore", targets: ["MutoCore"]),
        .library(name: "MutoAdapters", targets: ["MutoAdapters"]),
        .library(name: "MutoGIF", targets: ["MutoGIF"]),
        .library(name: "MutoDevHTTP", targets: ["MutoDevHTTP"]),
        .executable(name: "muto", targets: ["muto"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0")
    ],
    targets: [
        .target(name: "MutoCore"),
        .target(name: "MutoAdapters", dependencies: ["MutoCore"]),
        .target(name: "MutoGIF", dependencies: ["MutoCore"]),
        .target(name: "MutoDevHTTP", dependencies: ["MutoCore"]),
        .executableTarget(
            name: "muto",
            dependencies: [
                "MutoCore",
                "MutoAdapters",
                "MutoGIF",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ]
        ),
        .testTarget(name: "MutoCoreTests", dependencies: ["MutoCore"]),
        .testTarget(name: "MutoGIFTests", dependencies: ["MutoCore", "MutoGIF"]),
        .testTarget(name: "MutoDevHTTPTests", dependencies: ["MutoCore", "MutoDevHTTP"]),
        .testTarget(name: "MutoAdapterTests", dependencies: ["MutoCore", "MutoAdapters", "MutoGIF"])
    ],
    swiftLanguageModes: [.v6]
)
