// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tuck",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "TuckCore"),
        .executableTarget(name: "Tuck", dependencies: ["TuckCore"]),
        .testTarget(name: "TuckCoreTests", dependencies: ["TuckCore"]),
    ]
)
