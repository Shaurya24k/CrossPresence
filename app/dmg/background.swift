// Draws the disk image background at 1x and 2x. The design sits in the top-left 660x420 points, the size
// of the window; the colour carries on beyond it, because Finder may open the disk in a larger window or tab.
// The base colour is a mid tone so Finder's labels stay readable in light and dark mode.
import AppKit
let out = CommandLine.arguments[1], W: CGFloat = 660, H: CGFloat = 420
let fullW: CGFloat = 2600, fullH: CGFloat = 1600
func color(_ hex: Int, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, top: CGFloat, _ alpha: CGFloat = 1) {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    let t = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor.white.withAlphaComponent(alpha)])
    t.draw(at: NSPoint(x: (W - t.size().width) / 2, y: H - top - t.size().height))
}
for scale in [1, 2] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(fullW) * scale, pixelsHigh: Int(fullH) * scale, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: fullW, height: fullH)
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // flat, so the large area outside the design compresses to almost nothing
    color(0x656ED8).setFill()
    NSRect(x: 0, y: 0, width: fullW, height: fullH).fill()
    // from here on, (0, 0) is the bottom-left corner of the design
    let move = NSAffineTransform()
    move.translateX(by: 0, yBy: fullH - H)
    move.concat()
    // soft glows
    for (x, y, r, a) in [(90.0, 400.0, 260.0, 0.16), (610.0, 30.0, 300.0, 0.12)] {
        NSGradient(starting: NSColor.white.withAlphaComponent(a), ending: NSColor.white.withAlphaComponent(0))!
            .draw(fromCenter: NSPoint(x: x, y: y), radius: 0, toCenter: NSPoint(x: x, y: y), radius: r, options: [])
    }
    text("CrossPresence", 28, .bold, top: 32)
    text("Drag the app into your Applications folder", 14, .medium, top: 70, 0.9)
    // arrow between the icons (centres at x 175 and 485, 205 from the top)
    let y = H - 200, arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 268, y: y - 6))
    arrow.curve(to: NSPoint(x: 390, y: y - 6), controlPoint1: NSPoint(x: 305, y: y + 26), controlPoint2: NSPoint(x: 353, y: y + 26))
    arrow.move(to: NSPoint(x: 370, y: y - 4))
    arrow.line(to: NSPoint(x: 391, y: y - 7))
    arrow.line(to: NSPoint(x: 386, y: y + 14))
    arrow.lineWidth = 5; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
    NSColor.white.setStroke(); arrow.stroke()
    // first-open hint
    let pill = NSBezierPath(roundedRect: NSRect(x: 70, y: 28, width: W - 140, height: 52), xRadius: 16, yRadius: 16)
    color(0x1E1B4B, 0.28).setFill(); pill.fill()
    text("Blocked the first time you open it?", 12.5, .semibold, top: H - 74)
    text("System Settings  ›  Privacy & Security  ›  Open Anyway", 12.5, .regular, top: H - 55, 0.92)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/bg\(scale == 2 ? "@2x" : "").png"))
}
