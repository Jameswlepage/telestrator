import AppKit
// Usage: icon <out.iconset>
let out = CommandLine.arguments[1]
try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform(); t.scale(by: CGFloat(px) / 1024); t.concat()
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.16, green: 0.50, blue: 0.27, alpha: 1), ending: NSColor(srgbRed: 0.07, green: 0.31, blue: 0.16, alpha: 1))!.draw(in: tile, angle: -90)
    tile.addClip()
    NSColor.white.withAlphaComponent(0.28).setStroke()
    for y in stride(from: 238, through: 786, by: 137) {
        let l = NSBezierPath(); l.lineWidth = 10
        l.move(to: NSPoint(x: 100, y: y)); l.line(to: NSPoint(x: 924, y: y)); l.stroke()
    }
    let r = NSBezierPath(); r.lineWidth = 64; r.lineCapStyle = .round; r.lineJoinStyle = .round
    r.move(to: NSPoint(x: 290, y: 260))
    r.curve(to: NSPoint(x: 720, y: 720), controlPoint1: NSPoint(x: 290, y: 640), controlPoint2: NSPoint(x: 480, y: 700))
    r.move(to: NSPoint(x: 590, y: 830)); r.line(to: NSPoint(x: 730, y: 720)); r.line(to: NSPoint(x: 610, y: 585))
    NSColor(srgbRed: 1, green: 0.84, blue: 0.04, alpha: 1).setStroke(); r.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] {
    try! render(s).write(to: URL(fileURLWithPath: "\(out)/icon_\(s)x\(s).png"))
    try! render(s * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(s)x\(s)@2x.png"))
}
