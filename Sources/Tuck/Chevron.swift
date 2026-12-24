import AppKit

/// ‹ when tucked, › when open. It switches at once: the system's fold is the only animation.
@MainActor
enum Chevron {
    static let tucked = image(direction: -1)
    static let open = image(direction: 1)

    private static func image(direction: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: 14, height: 16), flipped: false) { rect in
            let path = NSBezierPath()
            path.move(to: NSPoint(x: rect.midX - direction * 2.25, y: rect.midY + 4.5))
            path.line(to: NSPoint(x: rect.midX + direction * 2.25, y: rect.midY))
            path.line(to: NSPoint(x: rect.midX - direction * 2.25, y: rect.midY - 4.5))
            path.lineWidth = 1.75
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
