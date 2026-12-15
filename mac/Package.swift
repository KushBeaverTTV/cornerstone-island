// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CornerstoneIsland",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "IslandCore"),
        .executableTarget(name: "CornerstoneIsland", dependencies: ["IslandCore"]),
        .executableTarget(name: "cornerstone-island", dependencies: ["IslandCore"], path: "Sources/cornerstone-island-cli"),
        .testTarget(name: "IslandCoreTests", dependencies: ["IslandCore"]),
    ]
)
