import Carbon.HIToolbox
import Testing
@testable import Telestrator

/// Feeds key events straight to the shield and records what other apps would see. Nothing is sent to the system.
@MainActor
struct OptionShieldTests {
    private let shift = CGEventFlags.maskShift.rawValue | SideBit.rightShift
    private let option = CGEventFlags.maskAlternate.rawValue | SideBit.rightOption
    private let command = CGEventFlags.maskCommand.rawValue | SideBit.rightCommand

    private struct Press { var after = 0; let key: Int; let flags: UInt64 }

    private func run(_ presses: [Press]) async throws -> (seen: [String], hid: Bool) {
        let shield = OptionShield()
        var seen: [String] = [], hid = false
        func name(_ e: CGEvent) -> String {
            let keys = [kVK_RightShift: "shift", kVK_RightOption: "option", kVK_RightCommand: "command"]
            let held = [(CGEventFlags.maskShift, "⇧"), (.maskAlternate, "⌥"), (.maskCommand, "⌘")].filter { e.flags.contains($0.0) }.map(\.1).joined()
            return "\(keys[Int(e.getIntegerValueField(.keyboardEventKeycode))] ?? "?") \(held)"
        }
        shield.post = { seen.append(name($0)) }
        for p in presses {
            if p.after > 0 { try await Task.sleep(for: .milliseconds(p.after)) }
            let e = try #require(CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(p.key), keyDown: true))
            e.type = .flagsChanged
            e.flags = CGEventFlags(rawValue: p.flags)
            if let out = shield.handle(e) { seen.append(name(out)) }
            hid = hid || shield.isHiding
        }
        try await Task.sleep(for: .milliseconds(120))
        #expect(!shield.isHiding)
        return (seen, hid)
    }

    @Test func shiftFirstHidesOption() async throws {
        let r = try await run([Press(key: kVK_RightShift, flags: shift), Press(key: kVK_RightOption, flags: shift | option),
                               Press(key: kVK_RightOption, flags: shift), Press(key: kVK_RightShift, flags: 0)])
        #expect(r.seen == ["shift ⇧", "shift "] && r.hid)
    }

    @Test func releasingShiftFirstStillHidesOption() async throws {
        let r = try await run([Press(key: kVK_RightShift, flags: shift), Press(key: kVK_RightOption, flags: shift | option),
                               Press(key: kVK_RightShift, flags: option), Press(key: kVK_RightOption, flags: 0)])
        #expect(r.seen == ["shift ⇧", "shift "] && r.hid)
    }

    @Test func optionJustBeforeShiftIsHidden() async throws {
        let r = try await run([Press(key: kVK_RightOption, flags: option), Press(key: kVK_RightShift, flags: shift | option),
                               Press(key: kVK_RightOption, flags: shift), Press(key: kVK_RightShift, flags: 0)])
        #expect(r.seen == ["shift ⇧", "shift "] && r.hid)
    }

    @Test func optionAloneGetsThrough() async throws {
        let held = try await run([Press(key: kVK_RightOption, flags: option), Press(after: 200, key: kVK_RightOption, flags: 0)])
        #expect(held.seen == ["option ⌥", "option "] && !held.hid)
        let tapped = try await run([Press(key: kVK_RightOption, flags: option), Press(key: kVK_RightOption, flags: 0)])
        #expect(tapped.seen == ["option ⌥", "option "] && !tapped.hid)
    }

    @Test func otherCombinationsKeepTheirOrder() async throws {
        let r = try await run([Press(key: kVK_RightOption, flags: option), Press(key: kVK_RightCommand, flags: command | option),
                               Press(key: kVK_RightCommand, flags: option), Press(key: kVK_RightOption, flags: 0)])
        #expect(r.seen == ["option ⌥", "command ⌥⌘", "command ⌥", "option "] && !r.hid)
    }
}
