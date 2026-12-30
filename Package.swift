// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "kurgu",
    platforms: [.macOS("26.0")],
    targets: [
        .target(name: "KurguCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "kurgu", dependencies: ["KurguCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "KurguCoreTests", dependencies: ["KurguCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
