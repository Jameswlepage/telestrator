// swift-tools-version: 6.2
import PackageDescription

let settings: [SwiftSetting] = [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "Telestrator",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "Telestrator", swiftSettings: settings),
        .testTarget(name: "TelestratorTests", dependencies: ["Telestrator"], swiftSettings: settings),
    ],
    swiftLanguageModes: [.v5]
)
