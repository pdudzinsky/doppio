import AppKit

/// How the time window and the recovery guide are seen: the dark or the light appearance, and whether Increase
/// Contrast is on (then the track has edges, and the ticks, the numerals, the sun and the moon, the readout and the
/// markers are stronger; in the guide the boxes' edges and the secondary text). The colours themselves are the
/// system's: the window background, the label greys, the system fills and the accent colour, each resolved in the
/// appearance the view draws in.
struct LimitLook {
    let dark: Bool
    let highContrast: Bool

    /// For `--snapshot` only: the Increase Contrast look without the setting. The system applies the
    /// high-contrast appearances itself; NSAppearance(named:) with their names gives the plain ones.
    nonisolated(unsafe) static var snapshotContrast = false

    init(_ appearance: NSAppearance) {
        let match = appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua,
                                                .accessibilityHighContrastDarkAqua])
        dark = match == .darkAqua || match == .accessibilityHighContrastDarkAqua
        highContrast = Self.snapshotContrast || match == .accessibilityHighContrastAqua
            || match == .accessibilityHighContrastDarkAqua
    }
}

/// The time window's background: the standard window background, nothing on it. The window can be dragged by it.
final class LimitBackdrop: NSView {
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.fill()
    }
}
