import AppKit

/// Anything placed on the canvas.
protocol Mark: AnyObject {
    var layer: CALayer { get }
    func drag(to p: CGPoint)
}

/// A filled circle with a number in it.
final class Badge: Mark {
    let layer = CALayer(), number: Int

    init(number: Int, ink: Ink, size: CGFloat, at p: CGPoint, scale: CGFloat) {
        self.number = number
        let image = Self.image(number: number, ink: ink, size: size)
        layer.contentsScale = scale
        layer.contents = image.layerContents(forContentsScale: scale)
        layer.bounds.size = image.size
        drag(to: p)
    }

    func drag(to p: CGPoint) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.position = p
        CATransaction.commit()
    }

    /// Also used as the cursor, so you see the next number before placing it.
    static func image(number: Int, ink: Ink, size: CGFloat) -> NSImage {
        let pad: CGFloat = 2, side = size + pad * 2
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            let circle = NSBezierPath(ovalIn: NSRect(x: pad, y: pad, width: size, height: size))
            ink.color.setFill(); circle.fill()
            NSColor.black.withAlphaComponent(0.35).setStroke(); circle.lineWidth = 1.5; circle.stroke()

            let text = String(number)
            let base = NSFont.systemFont(ofSize: size * [0.62, 0.52, 0.4][min(text.count, 3) - 1], weight: .bold)
            let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 0) } ?? base
            let label = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: ink.prefersDarkIcon ? NSColor.black : .white])
            // Centre on the digits themselves, not the line box.
            label.draw(at: NSPoint(x: (side - label.size().width) / 2, y: side / 2 - font.capHeight / 2 + font.descender))
            return true
        }
    }
}

/// One mark: a coloured line over a soft dark edge, so it reads on any background.
final class Stroke: Mark {
    let layer = CALayer()
    private let edge = CAShapeLayer(), line = CAShapeLayer()
    private let tool: Tool, width: CGFloat
    private var points: [CGPoint]
    /// Adds an arrowhead to a freehand line, for curved routes.
    private var headed = false
    func toggleHead() { headed.toggle(); redraw() }

    init(tool: Tool, color: NSColor, width: CGFloat, at p: CGPoint, scale: CGFloat) {
        self.tool = tool
        self.width = width
        points = [p]
        for l in [edge, line] {
            l.fillColor = nil
            l.lineCap = .round
            l.lineJoin = .round
            l.contentsScale = scale
            layer.addSublayer(l)
        }
        line.strokeColor = color.cgColor
        line.lineWidth = width
        edge.strokeColor = NSColor.black.withAlphaComponent(0.35).cgColor
        edge.lineWidth = width + 3
        redraw()
    }

    func drag(to p: CGPoint) {
        if tool == .pen {
            guard let last = points.last, hypot(p.x - last.x, p.y - last.y) >= 1.5 else { return }
            points.append(p)
        } else {
            points = [points[0], p]
        }
        redraw()
    }

    private func redraw() {
        let path = CGMutablePath(), first = points[0], last = points[points.count - 1]
        if tool == .box, points.count == 2 {
            let r = CGRect(x: min(first.x, last.x), y: min(first.y, last.y), width: abs(last.x - first.x), height: abs(last.y - first.y))
            let radius = min(12, r.width / 2, r.height / 2)
            path.addRoundedRect(in: r, cornerWidth: radius, cornerHeight: radius)
        } else {
            path.move(to: first)
            if points.count < 3 {
                // The tiny offset makes a single click show up as a dot.
                path.addLine(to: points.count == 2 ? last : CGPoint(x: first.x + 0.01, y: first.y))
            } else {
                for i in 1..<(points.count - 1) {
                    let a = points[i], b = points[i + 1]
                    path.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
                }
                path.addLine(to: last)
            }
            if tool == .arrow || headed { addHead(to: path) }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edge.path = path
        line.path = path
        CATransaction.commit()
    }

    private func addHead(to path: CGMutablePath) {
        let tip = points[points.count - 1], size = 14 + width * 2.6
        // Aim along the last stretch of the line, not the last (jittery) pixel.
        guard let back = points.last(where: { hypot($0.x - tip.x, $0.y - tip.y) >= size * 0.8 }) ?? points.first,
              back != tip else { return }
        let angle = atan2(tip.y - back.y, tip.x - back.x)
        func wing(_ off: CGFloat) -> CGPoint {
            CGPoint(x: tip.x - size * cos(angle + off), y: tip.y - size * sin(angle + off))
        }
        path.move(to: wing(0.55))
        path.addLine(to: tip)
        path.addLine(to: wing(-0.55))
    }
}
