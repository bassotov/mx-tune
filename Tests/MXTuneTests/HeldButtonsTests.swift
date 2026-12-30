import Testing
@testable import MXTune

/// Every press MX Tune posts gets exactly one release, including when it is switched off mid-press.
struct HeldButtonsTests {
    let back: UInt16 = 0x53, forward: UInt16 = 0x56
    func action(_ cid: UInt16) -> Action? { cid == back ? .back : cid == forward ? .forward : nil }

    @Test func pressAndRelease() {
        var held = HeldButtons()
        #expect(held.report([back], action: action) == [.down(back, .back)])
        #expect(held.report([back], action: action) == [])
        #expect(held.report([], action: action) == [.up(back, .back)])
    }

    @Test func switchedOffMidPressReleasesOnce() {
        var held = HeldButtons()
        _ = held.report([back], action: action)
        #expect(held.stopListening() == [.back])
        #expect(held.stopListening() == [])
    }

    /// The mouse still reports while the buttons are handed back. The finger is still down, or a
    /// second button joins: neither may press anything again.
    @Test func reportsDuringHandBackPressNothing() {
        var held = HeldButtons()
        _ = held.report([back], action: action)
        _ = held.stopListening()
        #expect(held.report([back], action: action) == [])
        #expect(held.report([back, forward], action: action) == [])
        #expect(held.report([], action: action) == [])
        #expect(held.releaseAll() == [])
    }

    @Test func worksAgainAfterSwitchingBackOn() {
        var held = HeldButtons()
        _ = held.report([back], action: action)
        _ = held.stopListening()
        held.startListening()
        #expect(held.report([back], action: action) == [.down(back, .back)])
        #expect(held.report([], action: action) == [.up(back, .back)])
    }

    @Test func reconnectReleasesAndKeepsListening() {
        var held = HeldButtons()
        _ = held.report([back, forward], action: action)
        #expect(held.releaseAll().count == 2)
        #expect(held.report([back], action: action) == [.down(back, .back)])
    }

    @Test func unknownControlIsIgnored() {
        var held = HeldButtons()
        #expect(held.report([0x99], action: action) == [])
        #expect(held.report([], action: action) == [])
    }
}
