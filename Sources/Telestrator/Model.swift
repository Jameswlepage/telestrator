import AppKit
import Observation

enum Tool: String, CaseIterable {
    case pen, arrow, box, number

    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .pen: "scribble.variable"
        case .arrow: "arrow.up.right"
        case .box: "rectangle"
        case .number: "1.circle"
        }
    }
    var key: String {
        switch self {
        case .pen: "J"
        case .arrow: "K"
        case .box: "L"
        case .number: "N"
        }
    }
}

struct Ink: Identifiable {
    let id: Int
    let name: String
    let key: String
    let color: NSColor
    let prefersDarkIcon: Bool

    static let all = [
        Ink(id: 0, name: "Yellow", key: "7", color: NSColor(srgbRed: 1.00, green: 0.84, blue: 0.04, alpha: 1), prefersDarkIcon: true),
        Ink(id: 1, name: "Red", key: "8", color: NSColor(srgbRed: 1.00, green: 0.23, blue: 0.19, alpha: 1), prefersDarkIcon: false),
        Ink(id: 2, name: "Blue", key: "9", color: NSColor(srgbRed: 0.10, green: 0.52, blue: 1.00, alpha: 1), prefersDarkIcon: false),
        Ink(id: 3, name: "White", key: "0", color: .white, prefersDarkIcon: true),
    ]
}

/// Everything the toolbar, menu, settings and canvas share.
@Observable
final class Model {
    static let widths: ClosedRange<Double> = 3...24
    static let numberSizes: ClosedRange<Double> = 24...80

    @ObservationIgnored private let store: UserDefaults

    var tool: Tool { didSet { store.set(tool.rawValue, forKey: "tool"); penChanged() } }
    var inkIndex: Int { didSet { store.set(inkIndex, forKey: "ink"); penChanged() } }
    var width: Double { didSet { store.set(width, forKey: "lineWidth"); penChanged() } }
    var numberSize: Double { didSet { store.set(numberSize, forKey: "numberSize"); penChanged() } }
    var keepsDrawings: Bool { didSet { store.set(keepsDrawings, forKey: "keepsDrawings") } }
    var hidesFromCapture: Bool { didSet { store.set(hidesFromCapture, forKey: "hidesFromCapture") } }
    var toolbarVisible: Bool { didSet { store.set(toolbarVisible, forKey: "toolbarVisible") } }

    /// Draw with ⇧⌥ rather than ⌘⇧. Takes effect once Accessibility is allowed.
    var prefersOption: Bool { didSet { store.set(prefersOption, forKey: "prefersOption") } }
    var optionReady = false
    var drawKeys: String { optionReady ? "right ⇧⌥" : "right ⌘⇧" }

    fileprivate(set) var isDrawing = false
    fileprivate(set) var hasMarks = false

    @ObservationIgnored private(set) lazy var canvas = Canvas(model: self)
    var ink: Ink { Ink.all[inkIndex] }

    init(store: UserDefaults = .standard) {
        self.store = store
        tool = store.string(forKey: "tool").flatMap(Tool.init) ?? .pen
        inkIndex = store.integer(forKey: "ink").clamped(to: 0...Ink.all.count - 1)
        width = (store.object(forKey: "lineWidth") as? Double ?? 10).clamped(to: Self.widths)
        numberSize = (store.object(forKey: "numberSize") as? Double ?? 40).clamped(to: Self.numberSizes)
        keepsDrawings = store.bool(forKey: "keepsDrawings")
        hidesFromCapture = store.object(forKey: "hidesFromCapture") as? Bool ?? true
        prefersOption = store.object(forKey: "prefersOption") as? Bool ?? true
        toolbarVisible = store.object(forKey: "toolbarVisible") as? Bool ?? true
    }

    func start(takingKeys: Bool = true) {
        guard !isDrawing else { return }
        isDrawing = true
        canvas.open(takingKeys: takingKeys)
    }

    func stop() {
        guard isDrawing else { return }
        isDrawing = false
        if !keepsDrawings { clear() }
        canvas.close()
    }

    func toggleDrawing() { isDrawing ? stop() : start() }

    /// Picking a tool starts drawing; picking the active one again stops.
    func pick(_ t: Tool) {
        if isDrawing && tool == t { stop() } else { tool = t; start() }
    }
    func pick(_ i: Ink) { inkIndex = i.id; start() }

    func undo() { canvas.removeLast() }
    func clear() { canvas.removeAll() }
    func marksChanged(_ count: Int) { hasMarks = count > 0 }

    /// Size of the current tool, from 0 to 1. Lines and numbers each remember their own.
    var size: Double {
        get {
            let r = sizeRange
            return ((tool == .number ? numberSize : width) - r.lowerBound) / (r.upperBound - r.lowerBound)
        }
        set {
            let r = sizeRange, v = r.lowerBound + newValue.clamped(to: 0...1) * (r.upperBound - r.lowerBound)
            if tool == .number { numberSize = v } else { width = v }
        }
    }
    private var sizeRange: ClosedRange<Double> { tool == .number ? Self.numberSizes : Self.widths }

    private func penChanged() { if isDrawing { canvas.refreshCursor() } }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
