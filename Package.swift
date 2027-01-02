// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "editlikeme",
    platforms: [.macOS("26.0")],
    targets: [
        .target(name: "EditCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "editlikeme", dependencies: ["EditCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "EditCoreTests", dependencies: ["EditCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
