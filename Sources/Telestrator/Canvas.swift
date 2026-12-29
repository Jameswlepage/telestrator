import AppKit
import Carbon.HIToolbox

/// The transparent sheets over each display.
final class Canvas {
    unowned let model: Model
    private(set) var panels: [CanvasPanel] = []
    private(set) var marks: [Mark] = []
    /// Set right after placing a number, so the next one doesn't cover it.
    var justPlaced = false { didSet { if justPlaced != oldValue, model.isDrawing { refreshCursor() } } }
    var nextNumber: Int { (marks.compactMap { ($0 as? Badge)?.number }.max() ?? 0) + 1 }

    init(model: Model) { self.model = model }

    var hasKeys: Bool { panels.contains { $0.isKeyWindow } }

    /// While the shortcut is only held, the keyboard stays with the user's app until the first mark,
    /// so ordinary ⌘⇧ shortcuts still reach it. Clicking the canvas then makes it key.
    func open(takingKeys: Bool) {
        NSApp.unhideWithoutActivation()
        if panels.isEmpty { panels = NSScreen.screens.map { CanvasPanel(screen: $0, model: model) } }
        for p in panels {
            p.catchesInput = true
            p.orderFrontRegardless()
        }
        let mouse = NSEvent.mouseLocation
        let active = panels.first { $0.frame.contains(mouse) } ?? panels.first
        if takingKeys { active?.makeKey() }
        active?.makeFirstResponder(active?.contentView)
        refreshCursor()
    }

    /// Hands the mouse and keyboard back. Drawings stay up only if there are any left to show.
    func close() {
        justPlaced = false
        for p in panels {
            p.endMark()
            p.orderOut(nil)
            p.catchesInput = false
            if !marks.isEmpty { p.orderFrontRegardless() }
        }
        if marks.isEmpty { panels = [] }
        NSCursor.arrow.set()
        Focus.giveBack()
    }

    func add(_ m: Mark) { marks.append(m); model.marksChanged(marks.count) }

    func removeLast() {
        marks.popLast()?.layer.removeFromSuperlayer()
        changed()
    }

    func removeAll() {
        marks.forEach { $0.layer.removeFromSuperlayer() }
        marks = []
        changed()
    }

    private func changed() {
        model.marksChanged(marks.count)
        if model.isDrawing { refreshCursor() }
        if marks.isEmpty && !model.isDrawing { panels.forEach { $0.orderOut(nil) }; panels = [] }
    }

    /// Displays were plugged in, unplugged or resized.
    func screensChanged() {
        removeAll()
        model.stop()
    }

    func refreshCursor() {
        panels.forEach { p in p.contentView.map { p.invalidateCursorRects(for: $0) } }
        cursor.set()
    }

    var cursor: NSCursor {
        if model.tool == .number {
            if justPlaced { return .arrow }
            let image = Badge.image(number: nextNumber, ink: model.ink, size: model.numberSize)
            return NSCursor(image: image, hotSpot: NSPoint(x: image.size.width / 2, y: image.size.height / 2))
        }
        let d = max(model.width, 8), pad: CGFloat = 3, side = d + pad * 2, color = model.ink.color
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            let dot = NSBezierPath(ovalIn: NSRect(x: pad, y: pad, width: d, height: d))
            color.setFill(); dot.fill()
            NSColor.black.withAlphaComponent(0.6).setStroke(); dot.lineWidth = 1.5; dot.stroke()
            return true
        }
        return NSCursor(image: image, hotSpot: NSPoint(x: side / 2, y: side / 2))
    }
}

/// A borderless window that floats over everything, on every space, without making Telestrator the active app.
class OverlayPanel: NSPanel {
    init(frame: NSRect, level: Int) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.level = NSWindow.Level(rawValue: level)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        canHide = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }
}

final class CanvasPanel: OverlayPanel {
    var catchesInput = true { didSet { ignoresMouseEvents = !catchesInput } }
    override var canBecomeKey: Bool { catchesInput }

    init(screen: NSScreen, model: Model) {
        super.init(frame: screen.frame, level: NSWindow.Level.screenSaver.rawValue)
        setFrame(screen.frame, display: false)
        backgroundColor = NSColor(white: 0, alpha: 0.01) // just enough to catch the mouse
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true
        contentView = CanvasView(model: model)
    }

    func endMark() { (contentView as? CanvasView)?.reset() }
}

final class CanvasView: NSView {
    unowned let model: Model
    private var current: Mark?
    /// Where a number was just placed, until the mouse moves clear of it.
    private var placedAt: CGPoint?

    init(model: Model) {
        self.model = model
        super.init(frame: .zero)
        wantsLayer = true
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .cursorUpdate, .mouseEnteredAndExited, .mouseMoved], owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func menu(for event: NSEvent) -> NSMenu? { nil }
    override func resetCursorRects() { if model.isDrawing { addCursorRect(bounds, cursor: model.canvas.cursor) } }
    override func cursorUpdate(with event: NSEvent) { if model.isDrawing { model.canvas.cursor.set() } }
    override func mouseEntered(with event: NSEvent) { cursorUpdate(with: event) }

    override func mouseDown(with e: NSEvent) { begin(e) }
    override func mouseDragged(with e: NSEvent) { extend(e) }
    override func mouseUp(with e: NSEvent) { finish(e) }
    override func rightMouseDown(with e: NSEvent) { begin(e) }
    override func rightMouseDragged(with e: NSEvent) { extend(e) }
    override func rightMouseUp(with e: NSEvent) { finish(e) }

    override func mouseMoved(with e: NSEvent) {
        guard let at = placedAt else { return }
        let p = convert(e.locationInWindow, from: nil)
        if hypot(p.x - at.x, p.y - at.y) > model.numberSize * 0.6 {
            placedAt = nil
            model.canvas.justPlaced = false
        }
    }

    func reset() {
        current = nil
        placedAt = nil
    }

    private func begin(_ e: NSEvent) {
        guard model.isDrawing else { return }
        let p = convert(e.locationInWindow, from: nil), scale = window?.backingScaleFactor ?? 2
        let mark: Mark = model.tool == .number
            ? Badge(number: model.canvas.nextNumber, ink: model.ink, size: model.numberSize, at: p, scale: scale)
            : Stroke(tool: model.tool, color: model.ink.color, width: model.width, at: p, scale: scale)
        layer?.addSublayer(mark.layer)
        model.canvas.add(mark)
        current = mark
        model.canvas.justPlaced = mark is Badge
    }

    private func extend(_ e: NSEvent) {
        current?.drag(to: convert(e.locationInWindow, from: nil))
    }

    private func finish(_ e: NSEvent) {
        extend(e)
        placedAt = current is Badge ? convert(e.locationInWindow, from: nil) : nil
        current = nil
    }

    // Grouped on the right of the keyboard, near the draw shortcut.
    override func keyDown(with e: NSEvent) {
        switch Int(e.keyCode) {
        case kVK_Return, kVK_Escape: model.stop()
        case kVK_ANSI_J: model.tool = .pen
        case kVK_ANSI_K: model.tool = .arrow
        case kVK_ANSI_L: model.tool = .box
        case kVK_ANSI_N: model.tool = .number
        case kVK_ANSI_7: model.inkIndex = 0
        case kVK_ANSI_8: model.inkIndex = 1
        case kVK_ANSI_9: model.inkIndex = 2
        case kVK_ANSI_0: model.inkIndex = 3
        case kVK_ANSI_LeftBracket: model.size -= 0.1
        case kVK_ANSI_RightBracket: model.size += 0.1
        case kVK_ANSI_Semicolon: (model.canvas.marks.last as? Stroke)?.toggleHead()
        case kVK_ANSI_U, kVK_ANSI_Z: model.undo()
        case kVK_Delete: model.clear()
        default: break // swallow, so stray keys don't beep
        }
    }

    // Swallow ⌘ shortcuts too, otherwise ⌘Q here would quit Telestrator instead of nothing.
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        guard model.isDrawing else { return false }
        // With ⌘⇧ held to draw, the plain drawing keys arrive here.
        if e.modifierFlags.isSuperset(of: [.command, .shift]) { keyDown(with: e) }
        else if Int(e.keyCode) == kVK_ANSI_Z { model.undo() }
        return true
    }
}
