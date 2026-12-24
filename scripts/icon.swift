// Draws the app icon. Usage: swift scripts/icon.swift <output.iconset>
import AppKit

let out = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024
    let plate = NSBezierPath(roundedRect: NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s), xRadius: 186 * s, yRadius: 186 * s)
    NSGradient(starting: NSColor(white: 0.20, alpha: 1), ending: NSColor(white: 0.09, alpha: 1))!.draw(in: plate, angle: -90)

    // Icons fading out as they slide behind the chevron.
    for (x, alpha) in [(270.0, 0.10), (400.0, 0.28), (530.0, 0.55)] {
        NSColor(white: 1, alpha: alpha).setFill()
        NSBezierPath(ovalIn: NSRect(x: (x - 38) * s, y: 474 * s, width: 76 * s, height: 76 * s)).fill()
    }
    let chevron = NSBezierPath()
    chevron.move(to: NSPoint(x: 762 * s, y: 652 * s))
    chevron.line(to: NSPoint(x: 682 * s, y: 512 * s))
    chevron.line(to: NSPoint(x: 762 * s, y: 372 * s))
    chevron.lineWidth = 58 * s
    chevron.lineCapStyle = .round
    chevron.lineJoinStyle = .round
    NSColor.white.setStroke()
    chevron.stroke()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try render(size).write(to: URL(fileURLWithPath: "\(out)/icon_\(size)x\(size).png"))
    try render(size * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(size)x\(size)@2x.png"))
}
