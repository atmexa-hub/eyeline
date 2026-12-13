// swift-tools-version: 6.0
// Eyeline is a macOS 15+ app. The executable links AppKit and is built by
// scripts/build-dmg.sh. Pass -D EYELINE_LIQUID_GLASS when compiling against
// the macOS 26 SDK so native Liquid Glass APIs are included.

import PackageDescription

let package = Package(
    name: "Eyeline",
    platforms: [
        .macOS(.v15),
    ],
    products: [
        .executable(name: "Eyeline", targets: ["Eyeline"]),
    ],
    targets: [
        .target(
            name: "EyelineCore",
            path: "Sources/EyelineCore"
        ),
        .executableTarget(
            name: "Eyeline",
            dependencies: ["EyelineCore"],
            path: "Sources/Eyeline",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("PDFKit"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .testTarget(
            name: "EyelineCoreTests",
            dependencies: ["EyelineCore"],
            path: "Tests/EyelineCoreTests"
        ),
    ]
)
