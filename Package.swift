// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ClipBar",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ClipBarCore"),
        .executableTarget(name: "ClipBar", dependencies: ["ClipBarCore"]),
        .testTarget(name: "ClipBarCoreTests", dependencies: ["ClipBarCore"]),
    ]
)
