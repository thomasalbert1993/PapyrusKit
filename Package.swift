// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "PapyrusKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v15),
    ],
    products: [
        // The layout: Foundation only, on every platform Swift runs on (Linux and Android included).
        .library(
            name: "PapyrusKitCore",
            targets: ["PapyrusKitCore"]
        ),
        // The Core Graphics engine, on iOS: re-exports PapyrusKitCore.
        .library(
            name: "PapyrusKit",
            targets: ["PapyrusKit"]
        ),
    ],
    targets: [
        .target(
            name: "PapyrusKitCore"
        ),
        .target(
            name: "PapyrusKit",
            dependencies: ["PapyrusKitCore"]
        ),
        .testTarget(
            name: "PapyrusKitCoreTests",
            dependencies: ["PapyrusKitCore"]
        ),
        .testTarget(
            name: "PapyrusKitTests",
            dependencies: ["PapyrusKit"],
            resources: [.process("Resources")]
        ),
    ]
)
