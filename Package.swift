// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Tide",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "TideCore"),
        .target(name: "TideSystem", dependencies: ["TideCore"]),
        .executableTarget(name: "TideWatchdog", dependencies: ["TideSystem"]),
        .executableTarget(
            name: "TideApp", dependencies: ["TideCore", "TideSystem"],
            swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "TideCoreTests", dependencies: ["TideCore"]),
        .testTarget(name: "TideSystemTests", dependencies: ["TideCore", "TideSystem", "TideWatchdog"]),
    ]
)
