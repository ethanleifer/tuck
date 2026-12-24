import CoreGraphics

/// The arithmetic behind folding the menu bar on macOS 27.
///
/// The system lays items out right to left and folds whatever doesn't fit. A wide
/// spacer therefore folds everything to its left, but only within a band:
///
///     < 3/8 of the screen   folds, and the system shows its own « button
///     3/8 ..< 1/2           folds cleanly
///     > 1/2                 the spacer itself is ejected and nothing folds
///
/// Measured on 27.2 with a 2056pt-wide display.
public enum Fold {
    /// Fraction of the screen to aim for: the middle of the clean band.
    static let target: CGFloat = 0.4375

    /// One length applies to every display, so the narrowest one decides. Wider
    /// displays still fold, but may show the system's « button.
    public static func spacerLength(screenWidths: [CGFloat]) -> CGFloat {
        guard let narrowest = screenWidths.min() else { return 0 }
        return (narrowest * target).rounded()
    }

    /// A shorter length to try after the system ejected the spacer, or nil to give up.
    public static func retryLength(after length: CGFloat) -> CGFloat? {
        let next = (length * 0.8).rounded()
        return next >= 200 ? next : nil
    }
}

public enum Arrangement: Equatable {
    /// The spacer sits directly left of the chevron.
    case ready
    /// Another icon is between them and would stay visible.
    case separated
    /// The spacer is on the right; folding now would hide the chevron itself.
    case swapped

    public init(spacer: CGRect, chevron: CGRect) {
        // The open spacer has no width, so when ready both start at the same point.
        if spacer.midX > chevron.midX {
            self = .swapped
        } else {
            // The slimmest real item is about 30pt wide.
            self = chevron.minX - spacer.maxX < 12 ? .ready : .separated
        }
    }
}

/// Bisects item positions, where larger means further left, for the slot beside the chevron.
public struct SlotSearch {
    public private(set) var next: Double?
    public private(set) var found: Double?
    private var low = 0.0
    private var high = 10_000.0
    private var triesLeft = 14

    public init(guess: Double) {
        next = min(max(guess, low), high)
    }

    public mutating func record(_ result: Arrangement) {
        guard let tried = next else { return }
        triesLeft -= 1
        switch result {
        case .ready:
            found = tried
            next = nil
            return
        case .swapped: low = tried
        case .separated: high = tried
        }
        // Real positions are under a few thousand; get there in one step, not several.
        let middle = low < 2_000 && high > 4_000 ? max(low + 1, 2_000) : (low + high) / 2
        next = triesLeft > 0 && high - low > 0.5 ? middle : nil
    }
}

public enum ClickTarget {
    /// How far left of the chevron an empty stretch of menu bar still counts as a click on it.
    static let reach: CGFloat = 200

    /// The empty strip beside the chevron that opens it while tucked. Never crosses the notch.
    public static func strip(chevron: CGRect, screen: CGRect, notchRightEdge: CGFloat?) -> CGRect {
        let left = max(chevron.minX - reach, notchRightEdge ?? screen.minX, screen.minX)
        return CGRect(x: left, y: chevron.minY, width: max(0, chevron.minX - left), height: chevron.height)
    }
}
