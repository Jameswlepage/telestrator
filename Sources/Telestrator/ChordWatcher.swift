import AppKit

/// Which side a modifier key is on. macOS reports these in the low bits of the event flags.
enum SideBit {
    static let leftShift: UInt64 = 0x02, rightShift: UInt64 = 0x04
    static let leftCommand: UInt64 = 0x08, rightCommand: UInt64 = 0x10
    static let leftOption: UInt64 = 0x20, rightOption: UInt64 = 0x40
}

/// Watches for two shortcuts made only of right-hand modifier keys: a pair to draw, and a double-tap of ⌘ (toolbar).
/// The pair is ⇧⌥ when OptionShield can keep Option away from other apps, otherwise ⌘⇧.
///
/// macOS hotkeys need a letter key, and event taps need a privacy permission. Reading the current
/// modifier state needs neither. Only modifier state and counts of key presses and clicks are read, never which key.
final class ChordWatcher {
    struct Mods: OptionSet {
        let rawValue: Int
        static let shift = Mods(rawValue: 1), command = Mods(rawValue: 2), other = Mods(rawValue: 4), option = Mods(rawValue: 8)
    }
    /// Running totals. A change means the modifiers are part of a normal shortcut or a ⌘-click.
    struct Activity: Equatable { var keys: UInt32 = 0, clicks: UInt32 = 0 }
    private enum State {
        case idle
        case command(since: TimeInterval, Activity)
        case draw(since: TimeInterval, Activity)
        case holding(keys: UInt32)
        case spent
    }

    var drawKeys: Mods = [.shift, .command]
    /// Set while OptionShield owns Option; otherwise Option belongs to someone else.
    var ownsOption: () -> Bool = { false }
    var onDrawTap: () -> Void = {}
    var onDrawHold: (Bool) -> Void = { _ in }
    var onToolbarTap: () -> Void = {}
    /// True once keys go to the canvas; until then a key press while holding belongs to the user's app.
    var canvasHasKeys: () -> Bool = { false }
    static let holdDelay = 0.25, tapLimit = 0.3, doubleTapGap = 0.4

    private var state = State.idle
    private var lastTap: (at: TimeInterval, Activity)?
    private var timer: Timer?
    private var activity: NSObjectProtocol?

    func start() {
        // Keeps App Nap from slowing the timer while nothing of ours is on screen.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Shortcut")
        let t = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.poll() } }
        t.tolerance = 0.01
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func poll() {
        func count(_ e: CGEventType) -> UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: e) }
        var raw = CGEventSource.flagsState(.combinedSessionState).rawValue
        let ours = ownsOption()
        if ours { raw &= ~(CGEventFlags.maskAlternate.rawValue | SideBit.leftOption | SideBit.rightOption) }
        step(Self.mods(raw).union(ours ? .option : []),
             Activity(keys: count(.keyDown), clicks: count(.leftMouseDown) &+ count(.rightMouseDown)),
             now: ProcessInfo.processInfo.systemUptime)
    }

    static func mods(_ raw: UInt64) -> Mods {
        var m: Mods = []
        // If a keyboard doesn't report sides, accept either.
        func side(_ mask: CGEventFlags, left: UInt64, right: UInt64, _ mod: Mods) {
            guard raw & mask.rawValue != 0 else { return }
            if raw & left != 0 { m.insert(.other) }
            if raw & right != 0 || raw & left == 0 { m.insert(mod) }
        }
        side(.maskShift, left: SideBit.leftShift, right: SideBit.rightShift, .shift)
        side(.maskCommand, left: SideBit.leftCommand, right: SideBit.rightCommand, .command)
        if raw & (CGEventFlags.maskControl.rawValue | CGEventFlags.maskAlternate.rawValue) != 0 { m.insert(.other) }
        return m
    }

    func step(_ mods: Mods, _ act: Activity, now: TimeInterval) {
        switch state {
        case .idle:
            if mods == drawKeys { state = .draw(since: now, act) }
            else if mods == .command { state = .command(since: now, act) }
        case let .command(since, a):
            if act != a { state = .spent }
            else if mods == drawKeys { state = .draw(since: now, act) }
            else if mods.isEmpty {
                state = .idle
                guard now - since < Self.tapLimit else { lastTap = nil; break }
                if let t = lastTap, since - t.at < Self.doubleTapGap, t.1 == act {
                    lastTap = nil
                    onToolbarTap()
                } else { lastTap = (now, act) }
            } else if mods != .command { state = .spent }
        case let .draw(since, a):
            if act != a { state = .spent }
            else if mods == drawKeys {
                if now - since >= Self.holdDelay { state = .holding(keys: act.keys); onDrawHold(true) }
            } else {
                state = .spent
                if mods.isSubset(of: drawKeys) { onDrawTap() }
            }
        case let .holding(k):
            if canvasHasKeys() { state = .holding(keys: act.keys) }
            if !mods.isSuperset(of: drawKeys) || (act.keys != k && !canvasHasKeys()) { state = .spent; onDrawHold(false) }
        case .spent: break
        }
        if case .spent = state {
            lastTap = nil
            if mods.isEmpty { state = .idle }
        }
    }
}
