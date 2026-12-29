import CoreGraphics
import Testing
@testable import Telestrator

/// Replays modifier states over time and checks what the watcher reports.
@MainActor
struct ChordWatcherTests {
    typealias Mods = ChordWatcher.Mods
    typealias Activity = ChordWatcher.Activity
    private let none = Activity(), key = Activity(keys: 1), click = Activity(clicks: 1)
    private let pair: Mods = [.shift, .command]

    private func run(_ steps: [(Double, Mods, Activity)], keys: Mods? = nil, canvasHasKeys: Bool = false) -> [String] {
        let w = ChordWatcher()
        var log: [String] = []
        if let keys { w.drawKeys = keys }
        w.onDrawTap = { log.append("tap") }
        w.onDrawHold = { log.append($0 ? "hold" : "release") }
        w.onToolbarTap = { log.append("toolbar") }
        w.canvasHasKeys = { canvasHasKeys }
        for (time, mods, activity) in steps { w.step(mods, activity, now: time) }
        return log
    }

    @Test func tapInEitherOrder() {
        #expect(run([(0, .command, none), (0.03, pair, none), (0.12, .command, none), (0.15, [], none)]) == ["tap"])
        #expect(run([(0, .shift, none), (0.03, pair, none), (0.12, .shift, none), (0.15, [], none)]) == ["tap"])
    }

    @Test func holdDrawsUntilReleased() {
        #expect(run([(0, pair, none), (0.26, pair, none), (1, pair, none), (1.1, .shift, none), (1.2, [], none)]) == ["hold", "release"])
    }

    @Test func drawingWhileHeldDoesNotEndIt() {
        #expect(run([(0, pair, none), (0.26, pair, none), (0.5, pair, click), (0.8, pair, Activity(keys: 1, clicks: 1)), (1, [], key)],
                    canvasHasKeys: true) == ["hold", "release"])
    }

    @Test func ordinaryShortcutsAreIgnored() {
        #expect(run([(0, pair, none), (0.1, pair, key), (0.2, [], key)]).isEmpty)
        #expect(run([(0, pair, none), (0.1, pair, click), (0.2, [], click)]).isEmpty)
    }

    @Test func slowOrdinaryShortcutBacksOut() {
        #expect(run([(0, pair, none), (0.26, pair, none), (0.4, pair, key), (0.6, pair, key), (0.7, [], key)]) == ["hold", "release"])
    }

    @Test func doubleTapCommandTogglesToolbar() {
        #expect(run([(0, .command, none), (0.09, [], none), (0.2, .command, none), (0.29, [], none)]) == ["toolbar"])
    }

    @Test func slowTapsAndCopyPasteDoNot() {
        #expect(run([(0, .command, none), (0.09, [], none), (0.9, .command, none), (0.99, [], none)]).isEmpty)
        #expect(run([(0, .command, none), (0.1, .command, key), (0.15, [], key), (0.25, .command, key), (0.3, .command, Activity(keys: 2)), (0.4, [], Activity(keys: 2))]).isEmpty)
    }

    @Test func shiftOptionReplacesCommandShift() {
        let option: Mods = [.shift, .option]
        #expect(run([(0, .shift, none), (0.05, option, none), (0.15, .shift, none), (0.2, [], none)], keys: option) == ["tap"])
        #expect(run([(0, pair, none), (0.1, [], none)], keys: option).isEmpty)
    }

    @Test func onlyRightHandKeysCount() {
        let shift = CGEventFlags.maskShift.rawValue, command = CGEventFlags.maskCommand.rawValue
        #expect(ChordWatcher.mods(shift | command | SideBit.rightShift | SideBit.rightCommand) == pair)
        #expect(ChordWatcher.mods(shift | command | SideBit.leftShift | SideBit.rightCommand) == [.other, .command])
        #expect(ChordWatcher.mods(shift | command) == pair) // keyboard that doesn't report sides
    }
}
