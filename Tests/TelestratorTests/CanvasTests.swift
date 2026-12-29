import AppKit
import Carbon.HIToolbox
import Testing
@testable import Telestrator

/// Draws on a real canvas with made-up mouse and key events. The canvas covers the screen for a moment.
@MainActor
@Suite(.serialized)
final class CanvasTests {
    private let suite = "telestrator.tests.\(UUID().uuidString)"
    private let model: Model

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
        model = Model(store: UserDefaults(suiteName: suite)!)
        model.start()
    }

    private func finish() {
        model.keepsDrawings = false
        model.clear()
        model.stop()
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private var panel: CanvasPanel { model.canvas.panels[0] }
    private var numbers: [Int] { model.canvas.marks.compactMap { ($0 as? Badge)?.number } }
    /// Height of the last line, to tell whether a flat one has an arrowhead.
    private var lineHeight: CGFloat { (model.canvas.marks.last?.layer.sublayers?.last as? CAShapeLayer)?.path?.boundingBox.height ?? -1 }

    private func press(_ key: Int) {
        panel.contentView?.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                                                          characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(key))!)
    }
    private func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    private func drag(from a: CGPoint, to b: CGPoint) {
        let view = panel.contentView!
        view.mouseDown(with: mouse(.leftMouseDown, a.x, a.y))
        view.mouseDragged(with: mouse(.leftMouseDragged, (a.x + b.x) / 2, (a.y + b.y) / 2))
        view.mouseUp(with: mouse(.leftMouseUp, b.x, b.y))
    }
    private func click(_ x: CGFloat) { drag(from: CGPoint(x: x, y: 300), to: CGPoint(x: x, y: 300)) }

    @Test func numbersCountUpAndUndoStepsBack() {
        defer { finish() }
        press(kVK_ANSI_N)
        click(100); click(200)
        press(kVK_ANSI_8) // changing colour keeps counting
        click(300)
        #expect(numbers == [1, 2, 3])
        press(kVK_ANSI_U)
        click(300)
        #expect(numbers == [1, 2, 3])
        press(kVK_Delete)
        click(100)
        #expect(numbers == [1])
    }

    @Test func nextNumberWaitsForTheMouseToMoveAway() {
        defer { finish() }
        press(kVK_ANSI_N)
        click(100)
        #expect(model.canvas.cursor == .arrow)
        panel.contentView?.mouseMoved(with: mouse(.mouseMoved, 300, 300))
        #expect(model.canvas.cursor != .arrow)
    }

    @Test func semicolonTogglesArrowhead() {
        defer { finish() }
        press(kVK_ANSI_J)
        drag(from: CGPoint(x: 100, y: 300), to: CGPoint(x: 400, y: 300))
        #expect(lineHeight < 1)
        press(kVK_ANSI_Semicolon)
        #expect(lineHeight > 10)
        press(kVK_ANSI_Semicolon)
        #expect(lineHeight < 1)
    }

    @Test func linesAndNumbersKeepTheirOwnSize() {
        defer { finish() }
        press(kVK_ANSI_N)
        let width = model.width, number = model.numberSize
        press(kVK_ANSI_RightBracket)
        #expect(model.numberSize > number && model.width == width)
        press(kVK_ANSI_J)
        model.size = 2
        #expect(model.width == Model.widths.upperBound)
        #expect(Model(store: UserDefaults(suiteName: suite)!).width == model.width)
    }

    @Test func stoppingClearsUnlessKept() {
        defer { finish() }
        drag(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 200, y: 200))
        model.keepsDrawings = true
        press(kVK_Return)
        #expect(!model.isDrawing && model.canvas.marks.count == 1)
        #expect(!model.canvas.panels.contains { !$0.ignoresMouseEvents }) // clicks reach your apps
        model.start()
        model.keepsDrawings = false
        press(kVK_Return)
        #expect(model.canvas.marks.isEmpty && model.canvas.panels.isEmpty)
    }
}
