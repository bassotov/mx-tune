import AppKit
import IOKit.hid

// Switches one copy of MX Tune off while a mouse button is held, with a second copy waiting, and
// records every press and release macOS sees, by the process that sent it. Needs a person at the
// mouse. Run it through run.sh, which gives both copies a throwaway home folder.

setvbuf(stdout, nil, _IOLBF, 0)
let arguments = CommandLine.arguments

// MARK: One copy of MX Tune

if arguments.count == 3, arguments[1] == "--copy" {
    let name = arguments[2]
    let mouse = MouseManager.shared
    var last = ""
    let report = {
        let state = mouse.deviceName != nil ? "attached" : mouse.heldElsewhere != nil ? "waiting" : "idle"
        if state != last { last = state; print("\(name) \(state)") }
    }
    Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { _ in report() }
    FileHandle.standardInput.readabilityHandler = { handle in
        let data = handle.availableData
        DispatchQueue.main.async {
            if data.isEmpty { mouse.stop(); exit(0) }
            // What MxtuneDroplet.deactivate() calls.
            mouse.stop()
            print("\(name) stopped")
        }
    }
    mouse.start()
    RunLoop.main.run()
    exit(0)
}

// MARK: The recorder

let started = Date()

/// The current instruction in large type over everything, for when the voice goes unheard.
/// Never takes focus or clicks.
NSApplication.shared.setActivationPolicy(.accessory)
let label = NSTextField(labelWithString: "")
let panel: NSPanel = {
    let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 900, height: 150),
                    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    p.level = .screenSaver
    p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    p.ignoresMouseEvents = true
    p.hidesOnDeactivate = false
    p.backgroundColor = .black
    label.font = .systemFont(ofSize: 34, weight: .semibold)
    label.textColor = .white
    label.alignment = .center
    label.frame = NSRect(x: 20, y: 50, width: 860, height: 50)
    p.contentView?.addSubview(label)
    p.center()
    return p
}()

func say(_ text: String) {
    label.stringValue = text
    panel.orderFrontRegardless()
    print(String(format: "%7.3f  >>> %@", Date().timeIntervalSince(started), text))
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/say")
    p.arguments = [text]
    try? p.run()
}
func note(_ text: String) { print(String(format: "%7.3f  %@", Date().timeIntervalSince(started), text)) }
func fail(_ text: String) -> Never { note("STOPPED: \(text)"); copies.forEach { $0.end() }; exit(2) }

final class Copy {
    let name: String
    let process = Process()
    private let input = Pipe(), output = Pipe()
    var state = "idle"
    init(_ name: String) {
        self.name = name
        process.executableURL = URL(fileURLWithPath: arguments[0])
        process.arguments = ["--copy", name]
        process.standardInput = input
        process.standardOutput = output
        output.fileHandleForReading.readabilityHandler = { [weak self] h in
            let text = String(decoding: h.availableData, as: UTF8.self)
            DispatchQueue.main.async {
                for line in text.split(separator: "\n") {
                    note("[\(line)]")
                    self?.state = String(line.split(separator: " ").last ?? "")
                }
            }
        }
    }
    func start() { try! process.run() }
    func switchOff() { input.fileHandleForWriting.write(Data("off\n".utf8)) }
    func end() {
        guard process.isRunning else { return }
        try? input.fileHandleForWriting.close()
        process.waitUntilExit()
    }
}
var copies: [Copy] = []

struct Seen { let at: Date; let from: String; let what: String; let down: Bool }
var seen: [Seen] = []
/// What run.sh maps the buttons to: harmless keys nothing listens to.
let testKeys: [Int64: String] = [79: "F18", 64: "F17", 90: "F20", 80: "F19"]
let buttonNames = ["F18": "back button", "F17": "forward button", "F20": "gesture button", "F19": "haptic thumb panel"]

/// Only the test keys and extra mouse buttons are looked at; other typing is ignored.
func record(_ type: CGEventType, _ e: CGEvent) {
    let what: String
    switch type {
    case .keyDown, .keyUp:
        guard let key = testKeys[e.getIntegerValueField(.keyboardEventKeycode)] else { return }
        what = key
    case .otherMouseDown, .otherMouseUp:
        what = "mouse button \(e.getIntegerValueField(.mouseEventButtonNumber))"
    default: return
    }
    let pid = Int32(e.getIntegerValueField(.eventSourceUnixProcessID))
    let from = copies.first { $0.process.processIdentifier == pid }?.name ?? (pid == 0 ? "mouse itself" : "pid \(pid)")
    let s = Seen(at: Date(), from: from, what: what, down: type == .keyDown || type == .otherMouseDown)
    seen.append(s)
    note("\(s.down ? "DOWN" : "UP  ") \(what) from \(from)")
}

let mask = [CGEventType.keyDown, .keyUp, .otherMouseDown, .otherMouseUp].reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                                  eventsOfInterest: mask, callback: { _, type, e, _ in
    record(type, e)
    return Unmanaged.passUnretained(e)
}, userInfo: nil) else { fail("no permission to watch input (Accessibility / Input Monitoring)") }
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)

/// Prints what the mouse itself reports, whichever copy is listening.
let reportBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
let hidManager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
IOHIDManagerSetDeviceMatching(hidManager, [kIOHIDVendorIDKey: 0x046D, kIOHIDDeviceUsagePageKey: 0xFF43,
                                           kIOHIDDeviceUsageKey: 0x0202] as CFDictionary)
IOHIDManagerRegisterInputReportCallback(hidManager, { _, _, _, _, _, r, n in
    // Unsolicited HID++ reports only: software id 0. Replies carry the copy's id.
    guard n >= 12, r[0] == 0x11, r[3] == 0x00 else { return }
    let hex = (2..<12).map { String(format: "%02x", r[$0]) }.joined(separator: " ")
    note("raw report \(hex)")
}, nil)
IOHIDManagerScheduleWithRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
IOHIDManagerOpen(hidManager, 0)

func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
@discardableResult
func wait(upTo seconds: Double, _ condition: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end { if condition() { return true }; RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    return condition()
}

var failures = 0
func check(_ ok: Bool, _ text: String) { note("\(ok ? "PASS" : "FAIL")  \(text)"); if !ok { failures += 1 } }

/// `key`: the key the button must send, or nil to take any remapped button.
func round(button: String, key expected: String?) {
    let droplet = Copy("droplet"), app = Copy("app")
    copies = [droplet, app]
    droplet.start()
    guard wait(upTo: 15, { droplet.state == "attached" }) else { fail("the first copy never got the mouse") }
    app.start()
    guard wait(upTo: 10, { app.state == "waiting" }) else { fail("the second copy did not wait") }
    wait(1)

    var prompt = "HOLD DOWN the \(button). Don't let go yet."
    while true {
        seen = []
        say(prompt)
        guard wait(upTo: 300, { seen.contains { $0.down } }) else { fail("no press in 5 minutes") }
        label.stringValue = "Keep holding…"
        wait(0.7)
        let right = seen[0].from == "droplet" && (expected == nil || seen[0].what == expected)
        if right, seen.count == 1 { break }
        prompt = right ? "Too short. HOLD DOWN the \(button) until I say let go." : "Wrong button. HOLD DOWN the \(button)."
        wait(upTo: 10) { seen.last?.down == false }
    }
    let key = seen[0].what
    note("holding the \(buttonNames[key] ?? key)")
    note("--- switching the droplet off, button still held")
    let off = Date()
    droplet.switchOff()
    let released = wait(upTo: 4) { seen.contains { !$0.down && $0.from == "droplet" } }
    let delay = seen.first { !$0.down }.map { $0.at.timeIntervalSince(off) } ?? 0
    check(released, String(format: "the held press was released (%.0f ms after switching off)", delay * 1000))
    let took = wait(upTo: 10) { app.state == "attached" }
    check(took, String(format: "the app took over by itself (%.1f s)", Date().timeIntervalSince(off)))
    wait(1.5)
    say("Let go.")
    wait(4)
    note("--- hold is over")
    check(seen.filter(\.down).count == 1, "one hold gave one press (saw \(seen.filter(\.down).count))")
    check(seen.filter { !$0.down }.count == 1, "one hold gave one release (saw \(seen.filter { !$0.down }.count))")

    seen = []
    say("Now click the same button once.")
    wait(upTo: 60) { seen.contains { !$0.down } }
    wait(1.5)
    check(seen.map(\.down) == [true, false] && seen.allSatisfy { $0.from == "app" && $0.what == key },
          "the first click after that works, once, from the app")
    copies.forEach { $0.end() }
    copies = []
    wait(1)
}

if !arguments.contains("--second-only") { round(button: "back button", key: "F18") }
round(button: "gesture button or thumb panel", key: nil)
say(failures == 0 ? "Done. All good." : "Done. \(failures) checks failed.")
wait(2)
exit(failures == 0 ? 0 : 1)
