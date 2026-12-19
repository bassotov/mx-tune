// swift-tools-version: 6.2
import PackageDescription

// The screenshot tool. It lives outside Droplet/ on purpose: the Store takes no executables
// besides the harness, so nothing here ships with the droplet.
//
// It compiles the droplet's own sources (`Sources/MXTuneShots/Droplet` is a symlink to
// Droplet/Sources/Mxtune) and the standalone app's panel (`Shared/`, symlinks into
// Sources/MXTune) into one module, so it can load the sample state and host each surface
// directly, without the harness's sidebar and stage chrome.
let package = Package(
    name: "MXTuneShots",
    platforms: [.macOS(.v26)],
    dependencies: [
        // Keep in step with Droplet/Package.swift; render.sh warns when the pins differ.
        .package(url: "https://gitlab.com/droppyformac1/droppykit.git", from: "1.36.0")
    ],
    targets: [
        .executableTarget(
            name: "MXTuneShots",
            dependencies: [.product(name: "DroppyKit", package: "droppykit")],
            exclude: ["Droplet/Localizable.xcstrings"],
            // The shared mouse code is Swift 5 mode.
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
