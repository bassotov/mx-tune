// swift-tools-version:6.2
import PackageDescription

// macOS 26 for Liquid Glass (`glassEffect`, `.glass` button styles). Swift 5 language mode keeps the
// existing code clear of Swift 6 strict-concurrency errors.
let package = Package(
    name: "MXTune",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "MXTune", path: "Sources/MXTune"),
        .testTarget(name: "MXTuneTests", dependencies: ["MXTune"], path: "Tests/MXTuneTests"),
    ],
    swiftLanguageModes: [.v5]
)
