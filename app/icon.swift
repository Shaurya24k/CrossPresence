// Draws the app icon into an .iconset folder.
import AppKit
let out = CommandLine.arguments[1]
for (pt, scale) in [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)] {
    let px = CGFloat(pt * scale)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(px), pixelsHigh: Int(px), bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let box = NSRect(x: 0, y: 0, width: px, height: px).insetBy(dx: px * 0.1, dy: px * 0.1)
    NSGradient(starting: NSColor(red: 0.42, green: 0.47, blue: 1, alpha: 1), ending: NSColor(red: 0.25, green: 0.22, blue: 0.75, alpha: 1))!
        .draw(in: NSBezierPath(roundedRect: box, xRadius: px * 0.18, yRadius: px * 0.18), angle: -90)
    let conf = NSImage.SymbolConfiguration(pointSize: px * 0.36, weight: .medium).applying(.init(paletteColors: [.white]))
    let s = NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: nil)!.withSymbolConfiguration(conf)!
    s.draw(in: NSRect(x: (px - s.size.width) / 2, y: (px - s.size.height) / 2, width: s.size.width, height: s.size.height))
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"))
}
