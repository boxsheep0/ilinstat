// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ilinstat",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle.git", exact: "2.11.1")
    ],
    targets: [
        .executableTarget(
            name: "ilinstat",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "ilinstatTests", dependencies: ["ilinstat"])
    ]
)
