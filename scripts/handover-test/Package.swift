// swift-tools-version:6.2
import PackageDescription

// Links the app's own mouse code (Shared/), so the test exercises what ships.
let package = Package(
    name: "HandoverTest",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "HandoverTest", path: "Sources/HandoverTest")
    ],
    swiftLanguageModes: [.v5]
)
