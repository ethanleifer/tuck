import AppKit

/// One stroke that bends: ‹ when tucked, › when open, passing through | on the way.
@MainActor
final class Chevron {
    private weak var button: NSStatusBarButton?
    private var bend: CGFloat
    private var animation: Task<Void, Never>?

    private static let duration: TimeInterval = 0.14 // ahead of the system's own fold, so a press feels instant

    init(button: NSStatusBarButton, tucked: Bool) {
        self.button = button
        bend = tucked ? -1 : 1
        button.image = Self.image(bend: bend)
    }

    func set(tucked: Bool) {
        let from = bend, to: CGFloat = tucked ? -1 : 1
        animation?.cancel()
        guard from != to, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            draw(to)
            return
        }
        let start = CACurrentMediaTime()
        animation = Task { [weak self] in
            while !Task.isCancelled {
                let t = min(1, (CACurrentMediaTime() - start) / Self.duration)
                let eased = 1 - pow(1 - t, 3)
                self?.draw(from + (to - from) * eased)
                if t >= 1 { return }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func draw(_ bend: CGFloat) {
        self.bend = bend
        button?.image = Self.image(bend: bend)
    }

    private static func image(bend: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: 14, height: 16), flipped: false) { rect in
            let path = NSBezierPath()
            path.move(to: NSPoint(x: rect.midX - bend * 2.25, y: rect.midY + 4.5))
            path.line(to: NSPoint(x: rect.midX + bend * 2.25, y: rect.midY))
            path.line(to: NSPoint(x: rect.midX - bend * 2.25, y: rect.midY - 4.5))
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
