import SwiftUI

struct ToolbarView: View {
    let model: Model
    var onClose: () -> Void = {}
    private let size: CGFloat = 36

    var body: some View {
        VStack(spacing: 4) {
            Capsule().fill(.tertiary).frame(width: 16, height: 4)
                .frame(width: size, height: 12)
                .accessibilityHidden(true)

            button("Point", symbol: "cursorarrow", hint: "Use your apps (Return)", selected: !model.isDrawing) { model.stop() }
            ForEach(Tool.allCases, id: \.self) { t in
                button(t.title, symbol: t.symbol, hint: "\(t.title) (\(t.key))", selected: model.isDrawing && model.tool == t, tinted: true) { model.pick(t) }
            }

            divider
            ForEach(Ink.all) { ink in swatch(ink) }
            divider
            SizeSlider(model: model)
            divider

            button("Undo", symbol: "arrow.uturn.backward", hint: "Undo (U)") { model.undo() }.disabled(!model.hasMarks)
            button("Clear", symbol: "trash", hint: "Clear (Delete)") { model.clear() }.disabled(!model.hasMarks)
            button("Hide Toolbar", symbol: "xmark", hint: "Hide toolbar (double-tap right ⌘)", action: onClose)
        }
        .padding(6)
        .contentShape(.capsule)
        .gesture(WindowDragGesture())
        .allowsWindowActivationEvents(true)
        .glassEffect(.regular, in: .capsule)
        .padding(20) // room for the glass shadow
        .onHover { inside in
            if inside { NSCursor.arrow.set() } else if model.isDrawing { model.canvas.cursor.set() }
        }
        .fixedSize()
    }

    private var divider: some View {
        Capsule().fill(.quaternary).frame(width: 20, height: 1).padding(.vertical, 4)
    }

    private func button(_ title: String, symbol: String, hint: String, selected: Bool = false, tinted: Bool = false,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(selected ? AnyShapeStyle(tinted && model.ink.prefersDarkIcon ? Color.black : .white) : AnyShapeStyle(.primary))
                .frame(width: size, height: size)
        }
        .buttonStyle(ToolStyle(fill: selected ? (tinted ? AnyShapeStyle(Color(nsColor: model.ink.color)) : AnyShapeStyle(Color.gray)) : nil))
        .help(hint)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func swatch(_ ink: Ink) -> some View {
        let selected = model.inkIndex == ink.id
        return Button { model.pick(ink) } label: {
            Circle().fill(Color(nsColor: ink.color))
                .overlay(Circle().strokeBorder(.black.opacity(0.15), lineWidth: 1))
                .frame(width: 16, height: 16)
                .padding(4)
                .overlay(Circle().strokeBorder(.primary, lineWidth: 2).opacity(selected ? 0.85 : 0))
                .frame(width: size, height: 28)
        }
        .buttonStyle(ToolStyle(fill: nil, hovers: false))
        .help("\(ink.name) (\(ink.key))")
        .accessibilityLabel(ink.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Thin at the bottom, thick at the top. The dot grows as you drag it up.
private struct SizeSlider: View {
    let model: Model
    private let height: CGFloat = 84, inset: CGFloat = 12

    var body: some View {
        let size = model.size
        ZStack(alignment: .bottom) {
            Wedge().fill(.tertiary).frame(width: 12, height: height - 8).frame(height: height)
            Circle().fill(Color(nsColor: model.ink.color))
                .overlay(Circle().strokeBorder(.black.opacity(0.2), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .frame(width: 10 + 14 * size, height: 10 + 14 * size)
                .frame(width: 24, height: 24)
                .offset(y: -size * (height - inset * 2))
        }
        .frame(width: 36, height: height)
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 0).onChanged { g in
            model.size = 1 - (g.location.y - inset) / (height - inset * 2)
        })
        .help("Size ([ and ])")
        .accessibilityElement()
        .accessibilityLabel("Size")
        .accessibilityValue(size.formatted(.percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { model.size += $0 == .increment ? 0.1 : -0.1 }
    }
}

private struct Wedge: Shape {
    func path(in r: CGRect) -> Path {
        let top = r.width / 2, bottom: CGFloat = 1.5
        var p = Path()
        p.addArc(center: CGPoint(x: r.midX, y: r.minY + top), radius: top, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addArc(center: CGPoint(x: r.midX, y: r.maxY - bottom), radius: bottom, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        p.closeSubpath()
        return p
    }
}

private struct ToolStyle: ButtonStyle {
    let fill: AnyShapeStyle?
    var hovers = true
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background { Circle().fill(fill ?? AnyShapeStyle(.primary.opacity(hovering && hovers && enabled ? 0.08 : 0))) }
            .contentShape(.rect)
            .opacity(enabled ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: hovering)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

// MARK: - Window

private final class FirstClickHostingView<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class ToolbarPanel: OverlayPanel, NSWindowDelegate {
    private let model: Model
    override var canBecomeKey: Bool { false } // the canvas, or the user's app, keeps the keyboard

    init(model: Model) {
        self.model = model
        super.init(frame: .zero, level: NSWindow.Level.screenSaver.rawValue + 1) // above the canvas
        allowsToolTipsWhenApplicationIsInactive = true
        let host = FirstClickHostingView(rootView: ToolbarView(model: model) { [model] in
            model.stop()
            model.toolbarVisible = false
        })
        contentView = host
        setContentSize(host.fittingSize)
        restorePosition()
        delegate = self
    }

    func sync() {
        sharingType = model.hidesFromCapture ? .none : .readOnly
        if model.toolbarVisible, !isVisible || alphaValue < 1 {
            keepOnScreen()
            if !isVisible { alphaValue = 0 }
            orderFrontRegardless()
            fade(to: 1)
        } else if !model.toolbarVisible, isVisible {
            fade(to: 0) { [weak self] in
                guard let self, !self.model.toolbarVisible else { return }
                self.orderOut(nil)
            }
        }
    }

    private func fade(to alpha: CGFloat, then: @escaping () -> Void = {}) {
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.15; animator().alphaValue = alpha }) {
            MainActor.assumeIsolated(then)
        }
    }

    func windowDidMove(_ n: Notification) {
        guard isVisible else { return }
        UserDefaults.standard.set([frame.minX, frame.maxY].map(Double.init), forKey: "toolbarTopLeft")
    }

    private func restorePosition() {
        if let p = UserDefaults.standard.array(forKey: "toolbarTopLeft") as? [Double], p.count == 2 {
            setFrameTopLeftPoint(NSPoint(x: p[0], y: p[1]))
        } else if let v = NSScreen.main?.visibleFrame {
            setFrameOrigin(NSPoint(x: v.minX, y: v.midY - frame.height / 2))
        }
        keepOnScreen()
    }

    func keepOnScreen() {
        let screen = NSScreen.screens.first { $0.frame.intersects(frame) } ?? NSScreen.main
        guard let v = screen?.visibleFrame else { return }
        setFrameOrigin(NSPoint(x: min(max(frame.minX, v.minX), v.maxX - frame.width),
                               y: min(max(frame.minY, v.minY), v.maxY - frame.height)))
    }
}
