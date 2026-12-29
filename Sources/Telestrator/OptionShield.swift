import AppKit
import Carbon.HIToolbox

/// Hides right Option from other apps, but only when right Shift is pressed with it.
///
/// Some apps trigger on Option alone, so ⇧⌥ would set them off. This sits ahead of them
/// and sees modifier keys only. A lone Option is passed on after a wait too short to notice, which is what lets
/// the two keys be pressed in either order. Needs the Accessibility permission.
final class OptionShield {
    private enum State { case passing, waiting(CGEvent), hidden }
    static let wait = 0.06
    private static let mark: Int64 = 0x54454C45 // tags events we pass on ourselves

    /// True while ⇧⌥ is ours and other apps can't see the Option part.
    var isHiding: Bool { if case .hidden = state { true } else { false } }
    var onChange: () -> Void = {}
    var post: (CGEvent) -> Void = { $0.post(tap: .cgSessionEventTap) }

    private var state = State.passing
    private var waitID = 0
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    var isRunning: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    func start() -> Bool {
        if isRunning { return true }
        stop()
        let callback: CGEventTapCallBack = { _, type, event, ctx in
            let shield = Unmanaged<OptionShield>.fromOpaque(ctx!).takeUnretainedValue()
            return MainActor.assumeIsolated {
                if type != .flagsChanged { shield.interrupted(); return Unmanaged.passUnretained(event) }
                guard let out = shield.handle(event) else { return nil }
                return Unmanaged.passUnretained(out)
            }
        }
        for place in [CGEventTapLocation.cghidEventTap, .cgSessionEventTap] where tap == nil {
            tap = CGEvent.tapCreate(tap: place, place: .headInsertEventTap, options: .defaultTap,
                                    eventsOfInterest: 1 << CGEventType.flagsChanged.rawValue, callback: callback,
                                    userInfo: Unmanaged.passUnretained(self).toOpaque())
        }
        guard let tap else { return false }
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        flush()
        state = .passing
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }

    /// macOS paused the tap. Forget any half-seen key press and carry on.
    private func interrupted() {
        flush()
        state = .passing
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        onChange()
    }

    /// Returns the event other apps should see, or nil to hide it.
    func handle(_ e: CGEvent) -> CGEvent? {
        guard e.getIntegerValueField(.eventSourceUserData) != Self.mark else { return e }
        defer { onChange() }
        let optionKey = e.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_RightOption)
        let optionDown = e.flags.rawValue & SideBit.rightOption != 0
        let others = ChordWatcher.mods(Self.withoutRightOption(e.flags).rawValue)

        switch state {
        case .passing:
            guard optionKey, optionDown else { return e }
            if others == .shift { state = .hidden; return nil }
            guard others.isEmpty, let copy = e.copy() else { return e }
            state = .waiting(copy)
            waitID += 1
            let id = waitID
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.wait) { [weak self] in
                guard let self, self.waitID == id else { return }
                self.flush()
            }
            return nil
        case .waiting:
            if optionDown, others == .shift {
                state = .hidden
                e.flags = Self.withoutRightOption(e.flags)
                return e
            }
            // Not our shortcut: hand over the held press, then this event, in order.
            flush()
            if let copy = e.copy() { send(copy) }
            return nil
        case .hidden:
            if !optionDown { state = .passing }
            if optionKey { return nil }
            e.flags = Self.withoutRightOption(e.flags)
            return e
        }
    }

    private func flush() {
        guard case let .waiting(e) = state else { return }
        state = .passing
        send(e)
    }

    private func send(_ e: CGEvent) {
        e.setIntegerValueField(.eventSourceUserData, value: Self.mark)
        post(e)
    }

    private static func withoutRightOption(_ f: CGEventFlags) -> CGEventFlags {
        var raw = f.rawValue & ~SideBit.rightOption
        if raw & SideBit.leftOption == 0 { raw &= ~CGEventFlags.maskAlternate.rawValue }
        return CGEventFlags(rawValue: raw)
    }
}

enum AccessibilityAccess {
    /// Shows macOS's own prompt, which links to the right page of System Settings.
    static func ask() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }
}
