// RecoveryGuideCommand.swift: CommandBox, a command in its box, and CopyButton, its Copy button.
import AppKit
import DoppioMenu

/// A command in a box with its copy button. The first aid's is large and its button is the window's default
/// (Return); a long command wraps between its words, the button beside its first line and the lines under it as
/// wide as the box, so even the longest path stays on one line in the smallest window.
final class CommandBox: NSView, GuideBlock {
    let prominent: Bool
    private let text: GuideText
    let button: CopyButton

    override var isFlipped: Bool { true }

    init(text: GuideText, button: CopyButton, prominent: Bool) {
        self.text = text
        self.button = button
        self.prominent = prominent
        super.init(frame: .zero)
        addSubview(text)
        addSubview(button)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// From the right edge to a copy button's, and to Open Terminal's beside step 1.
    static let buttonInset: CGFloat = 12

    func fit(width: CGFloat) -> CGFloat {
        let padX: CGFloat = prominent ? 16 : 12
        let padY: CGFloat = prominent ? 12 : 7
        let size = button.fixedSize
        // 12 pt from the box's right edge, large or small: the first aid's buttons (Open Terminal too) in one column.
        let buttonX = width - Self.buttonInset - size.width
        let textWidth = max(40, width - 2 * padX)
        // The button's room, beside the first line only.
        let reserved = min(textWidth - 40, 12 + size.width)
        var textHeight = text.fit(width: textWidth, besideFirstLine: reserved)
        // The first aid's command stays on one line: in a narrow window its button goes under it.
        if prominent, text.lineCount > 1 {
            let fullHeight = text.fit(width: textWidth)
            if text.lineCount == 1 {
                text.frame = NSRect(x: padX, y: padY, width: textWidth, height: fullHeight)
                button.frame = NSRect(x: buttonX, y: padY + fullHeight + 8, width: size.width, height: size.height)
                return ceil(button.frame.maxY + padY)
            }
            textHeight = text.fit(width: textWidth, besideFirstLine: reserved)
        }
        let line = text.firstLineHeight
        let height = ceil(max(textHeight, size.height) + 2 * padY)
        // One line: text and button in the box's middle; more: the button beside the first line.
        let single = text.lineCount == 1
        text.frame = NSRect(x: padX, y: single ? ((height - textHeight) / 2).rounded() : padY, width: textWidth,
                            height: textHeight)
        let middle = single ? height / 2 : padY + line / 2
        button.frame = NSRect(x: buttonX, y: (middle - size.height / 2).rounded(), width: size.width, height: size.height)
        return height
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius: CGFloat = prominent ? 12 : 8
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        (prominent ? GuideLook.heroFill : GuideLook.fill).setFill()
        path.fill()
        GuideLook.edge.setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// "Copy", then "Copied" for a moment; VoiceOver hears the command it copies. Its width stays the same in both.
final class CopyButton: GuideButton {
    let command: String
    private let text: MenuText
    private let prominent: Bool
    private(set) var fixedSize = NSSize(width: 80, height: 24)

    init(command: String, prominent: Bool, text: MenuText) {
        self.command = command
        self.text = text
        self.prominent = prominent
        super.init(frame: .zero)
        bezelStyle = .push
        controlSize = prominent ? .large : .small
        font = .systemFont(ofSize: NSFont.systemFontSize(for: controlSize), weight: prominent ? .semibold : .regular)
        imagePosition = .imageLeading
        imageHugsTitle = true
        if prominent { keyEquivalent = "\r" }
        measure()
        apply()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The arrow, not the command's I-beam: a wrapped command's text runs on under the button.
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    var showsCopied = false {
        didSet { if showsCopied != oldValue { apply() } }
    }

    private func apply() {
        title = showsCopied ? text.copied : text.copy
        image = RecoveryGuideView.symbol(showsCopied ? "checkmark" : "doc.on.doc", size: prominent ? 14 : 11,
                                         weight: showsCopied ? .semibold : .regular)
        // After the title and the image, which set a label of their own; on the cell, which VoiceOver asks.
        setAccessibilityLabel(text.copyLabel(command))
        cell?.setAccessibilityLabel(text.copyLabel(command))
    }

    /// The wider of "Copy" and "Copied", so the button keeps its size.
    private func measure() {
        var size = NSSize.zero
        for copied in [true, false] {
            showsCopied = copied
            apply()
            size.width = max(size.width, fittingSize.width)
            size.height = max(size.height, fittingSize.height)
        }
        showsCopied = false
        fixedSize = NSSize(width: ceil(size.width) + (prominent ? 12 : 6), height: ceil(size.height))
    }
}
