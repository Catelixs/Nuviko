// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Nuviko",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Nuviko", path: "Sources/Nuviko"),
        .testTarget(name: "NuvikoTests", dependencies: ["Nuviko"], path: "Tests/NuvikoTests")
    ]
)
