import AppKit

// MXTuneShots capture <raw-dir> [--light] [--scale N]
// MXTuneShots backgrounds <scenes.json>
// MXTuneShots compose <scenes.json> --raw <dir> --backgrounds <dir> --out <dir>
//                     [--store-assets <dir> --manifest <droplet.json>]
//
// scripts/screenshots/render.sh runs both; see the README next to it.

let arguments = Array(CommandLine.arguments.dropFirst())

func value(_ flag: String) -> String? {
    guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
    return arguments[i + 1]
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

func path(_ string: String) -> URL {
    URL(fileURLWithPath: string, relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath)).standardizedFileURL
}

// Never a Dock icon, never a window on screen, never focus.
NSApplication.shared.setActivationPolicy(.prohibited)

MainActor.assumeIsolated {
    do {
        switch arguments.first {
        case "capture":
            guard arguments.count > 1 else { fail("capture needs an output directory") }
            var options = Capture.Options()
            options.dark = !arguments.contains("--light")
            if let s = value("--scale"), let n = Double(s), n >= 1, n <= 6 { options.scale = n }
            try Capture.run(into: path(arguments[1]), options: options)
        case "backgrounds":
            // name<TAB>url per line, for render.sh to download.
            guard arguments.count > 1 else { fail("backgrounds needs scenes.json") }
            let spec = try JSONDecoder().decode(Spec.self, from: Data(contentsOf: path(arguments[1])))
            let used = Set(spec.scenes.map(\.background))
            for name in spec.backgrounds.keys.sorted() where used.contains(name) {
                print("\(name)\t\(spec.backgrounds[name]!)")
            }
        case "compose":
            guard arguments.count > 1 else { fail("compose needs scenes.json") }
            guard let raw = value("--raw"), let backgrounds = value("--backgrounds"), let out = value("--out") else {
                fail("compose needs --raw, --backgrounds and --out")
            }
            try Compose.run(
                spec: path(arguments[1]), raw: path(raw), backgrounds: path(backgrounds), out: path(out),
                storeAssets: value("--store-assets").map(path), manifest: value("--manifest").map(path)
            )
        default:
            fail("usage: MXTuneShots capture <dir> | compose <scenes.json> --raw <dir> --backgrounds <dir> --out <dir>")
        }
    } catch {
        fail("\(error)")
    }
}
exit(0)
