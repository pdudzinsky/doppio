// RecoveryGuideLook.swift: the guide's colours (GuideLook), its SF Symbol helpers and SymbolTile.
import AppKit

/// The colours of Doppio's own drawing in the guide; all of them the system's. With Increase Contrast the secondary
/// text takes the label colour and the boxes' edges get stronger.
enum GuideLook {
    static let secondaryText = NSColor(name: nil) { appearance in
        LimitLook(appearance).highContrast ? .labelColor : .secondaryLabelColor
    }
    static let edge = NSColor(name: nil) { appearance in
        LimitLook(appearance).highContrast ? .tertiaryLabelColor : .separatorColor
    }
    /// The other commands' boxes and the group of sections.
    static let fill = NSColor.quaternarySystemFill
    /// The first aid's command: the text background, a field to copy from. On macOS 26 it matches the window's
    /// background; the edge frames it, and its size and the accent Copy make it the first thing seen.
    static let heroFill = NSColor.textBackgroundColor
}

extension RecoveryGuideView {
    static func symbol(_ name: String, size: CGFloat, weight: NSFont.Weight = .regular) -> NSImage? {
        // An empty description: the symbol is drawn, the control around it says what it is.
        NSImage(systemSymbolName: name, accessibilityDescription: "")?
            .withSymbolConfiguration(.init(pointSize: size, weight: weight))
    }

    /// Draws a symbol in `color` (resolved for the view being drawn, so dark mode and Increase Contrast apply).
    static func draw(_ image: NSImage, in rect: NSRect, color: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.beginTransparencyLayer(in: rect, auxiliaryInfo: nil)
        image.draw(in: rect)
        color.set()
        rect.fill(using: .sourceIn)
        context.endTransparencyLayer()
        context.restoreGState()
    }
}

/// A rounded square in a system colour with a white SF Symbol: the System Settings look. Drawn, not an image view:
/// VoiceOver passes it by.
final class SymbolTile: NSView {
    private let image: NSImage?
    private let color: NSColor

    init(symbol: String?, side: CGFloat, symbolSize: CGFloat, color: NSColor) {
        self.color = color
        let name = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil ? nil : $0 }
            ?? "questionmark"
        image = NSImage(systemSymbolName: name, accessibilityDescription: "")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: symbolSize, weight: .medium)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.white])))
        super.init(frame: NSRect(x: 0, y: 0, width: side, height: side))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func isAccessibilityElement() -> Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.width * 0.24
        color.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        guard let image else { return }
        let size = image.size
        image.draw(in: NSRect(x: ((bounds.width - size.width) / 2).rounded(), y: ((bounds.height - size.height) / 2).rounded(),
                              width: size.width, height: size.height))
    }
}
