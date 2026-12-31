import AppKit

/// ‹ when tucked, › on a pill when open. It switches at once: the system's fold is the only animation.
///
/// The pill copies the one macOS puts behind an item whose menu is open. It's part of the image
/// because macOS 27 ignores `highlight(true)` outside a click.
@MainActor
enum Chevron {
    static let tucked = image(direction: -1)
    static let open = image(direction: 1)

    private static func image(direction: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: 28, height: 24), flipped: false) { rect in
            if direction > 0 {
                NSColor.black.withAlphaComponent(0.15).setFill()
                NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
            }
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
