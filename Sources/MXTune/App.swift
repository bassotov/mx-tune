import AppKit
import SwiftUI

@main
struct MXTuneApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() { Snapshot.runIfRequested() }

    var body: some Scene {
        MenuBarExtra {
            SettingsView()
        } label: {
            Image(nsImage: MouseGlyph.menuBarImage())
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var sigterm: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MouseManager.shared.start()
        if !AXIsProcessTrusted() {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
        // `kill`/logout should still hand the buttons back to the mouse.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        sigterm = source
    }

    func applicationWillTerminate(_ notification: Notification) {
        MouseManager.shared.shutdown()
    }
}
