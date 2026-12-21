// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ilinstat",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "ilinstat"),
        .testTarget(name: "ilinstatTests", dependencies: ["ilinstat"])
    ]
)
