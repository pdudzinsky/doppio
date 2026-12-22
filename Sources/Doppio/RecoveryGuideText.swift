// RecoveryGuideText.swift: GuideText, the guide's selectable text blocks, and LineBreaks, where their lines break.
import AppKit
import DoppioMenu

/// A block of the guide's text: read-only and selectable, as tall as its text at its width. TextKit 1, so the lines
/// break where the guide wants: a command only at its spaces (never inside "system/com.doppio.helper"), a sentence
/// never after a slash (not inside a path). Tab passes it by.
final class GuideText: NSTextView, GuideBlock {
    enum Style {
        case title, subtitle, body, subheading, groupLabel, raw, command, heroCommand
    }

    weak var guide: RecoveryGuideView?
    /// Put before the text when the whole guide is copied ("1. ").
    var copyPrefix = ""
    let style: Style
    private let wrap: LineBreaks

    init(_ string: NSAttributedString, style: Style) {
        self.style = style
        let storage = NSTextStorage(attributedString: string)
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 400, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        container.widthTracksTextView = false
        container.heightTracksTextView = false
        layout.addTextContainer(container)
        wrap = LineBreaks(command: style == .command || style == .heroCommand)
        layout.delegate = wrap
        super.init(frame: NSRect(x: 0, y: 0, width: 400, height: 20), textContainer: container)
        isEditable = false
        isSelectable = true
        drawsBackground = false
        textContainerInset = .zero
        isVerticallyResizable = false
        isHorizontallyResizable = false
        focusRingType = .none
        isAutomaticLinkDetectionEnabled = false
        usesFindBar = false
        isIncrementalSearchingEnabled = false
        allowsUndo = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func fit(width: CGFloat) -> CGFloat { fit(width: width, besideFirstLine: 0) }

    /// As tall as the text at `width`, its first line `reserved` points shorter (room for a button at its right);
    /// the lines under it take the whole width.
    func fit(width: CGFloat, besideFirstLine reserved: CGFloat) -> CGFloat {
        guard let container = textContainer, let layout = layoutManager else { return 0 }
        let width = max(1, width)
        container.size = NSSize(width: width, height: .greatestFiniteMagnitude)
        if reserved > 0, let storage = textStorage, storage.length > 0,
           let font = storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont {
            let line = layout.defaultLineHeight(for: font)
            container.exclusionPaths = [NSBezierPath(rect: NSRect(x: width - reserved, y: 0, width: reserved, height: line))]
        } else if !container.exclusionPaths.isEmpty {
            container.exclusionPaths = []
        }
        layout.ensureLayout(for: container)
        return ceil(layout.usedRect(for: container).height)
    }

    /// Where each line starts, as offsets in the text (the first is 0); for `--snapshot`'s check of the wrapping.
    var lineStarts: [Int] {
        guard let layout = layoutManager else { return [0] }
        var starts: [Int] = []
        var index = 0
        while index < layout.numberOfGlyphs {
            var range = NSRange()
            layout.lineFragmentRect(forGlyphAt: index, effectiveRange: &range)
            starts.append(layout.characterIndexForGlyph(at: range.location))
            index = NSMaxRange(range)
        }
        return starts.isEmpty ? [0] : starts
    }

    /// The height of the first line (to align a button or a number with it).
    var firstLineHeight: CGFloat {
        guard let layout = layoutManager, layout.numberOfGlyphs > 0 else { return 16 }
        return ceil(layout.lineFragmentUsedRect(forGlyphAt: 0, effectiveRange: nil).height)
    }

    var lineCount: Int {
        guard let layout = layoutManager else { return 1 }
        var count = 0
        var index = 0
        while index < layout.numberOfGlyphs {
            var range = NSRange()
            layout.lineFragmentRect(forGlyphAt: index, effectiveRange: &range)
            index = NSMaxRange(range)
            count += 1
        }
        return max(1, count)
    }

    override var canBecomeKeyView: Bool { false }

    /// ⌘A selects the whole guide as shown; ⌘C then copies all of it.
    override func selectAll(_ sender: Any?) {
        guard let guide else { return super.selectAll(sender) }
        guide.selectAllText()
    }

    override func copy(_ sender: Any?) {
        if guide?.copyAll() != true { super.copy(sender) }
    }

    /// Esc and ⌘. close the guide from the text too.
    override func cancelOperation(_ sender: Any?) {
        window?.performClose(sender)
    }

    // MARK: VoiceOver: headings are headings

    private var isHeading: Bool { style == .title || style == .subheading || style == .groupLabel }

    override func accessibilityRole() -> NSAccessibility.Role? {
        isHeading ? NSAccessibility.Role(rawValue: "AXHeading") : super.accessibilityRole()
    }

    override func accessibilityRoleDescription() -> String? {
        isHeading ? NSAccessibility.Role(rawValue: "AXHeading").description(with: nil) : super.accessibilityRoleDescription()
    }

    override func accessibilityLabel() -> String? {
        isHeading ? string : super.accessibilityLabel()
    }

    // MARK: Text

    static func paragraph(lineSpacing: CGFloat = 2, headIndent: CGFloat = 0) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        style.headIndent = headIndent
        style.lineBreakMode = .byWordWrapping
        return style
    }

    static func font(_ style: Style) -> NSFont {
        switch style {
        case .title: .systemFont(ofSize: 20, weight: .bold)
        case .subtitle, .body, .raw: .systemFont(ofSize: 13)
        case .subheading, .groupLabel: .systemFont(ofSize: 13, weight: .semibold)
        case .command: .monospacedSystemFont(ofSize: 12, weight: .regular)
        case .heroCommand: .monospacedSystemFont(ofSize: 17, weight: .medium)
        }
    }

    static func attributed(_ runs: [RecoveryGuide.Inline], style: Style) -> NSAttributedString {
        let base = font(style)
        // The subtitle in the label colour: it is the sentence that says to copy the command, not a side note.
        let color: NSColor = style == .raw ? GuideLook.secondaryText : .labelColor
        let paragraph = paragraph(lineSpacing: style == .title ? 0 : 2)
        let result = NSMutableAttributedString()
        for run in runs {
            let (string, font): (String, NSFont) = switch run {
            case .text(let text): (text, base)
            case .code(let code): (code, .monospacedSystemFont(ofSize: base.pointSize - 1, weight: .regular))
            case .strong(let text): (text, .systemFont(ofSize: base.pointSize, weight: .semibold))
            }
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
            if case .code = run { attributes[LineBreaks.together] = true }
            result.append(NSAttributedString(string: string, attributes: attributes))
        }
        return result
    }

    /// A command: monospaced; a wrapped line is indented by two characters, so it reads as the same command. The
    /// lines are 5 pt apart: a wrapped line runs on under the copy button, which is taller than the first line.
    static func command(_ command: String, prominent: Bool) -> NSAttributedString {
        let font = font(prominent ? .heroCommand : .command)
        let indent = 2 * font.maximumAdvancement.width
        return NSAttributedString(string: command, attributes: [
            .font: font, .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph(lineSpacing: prominent ? 2 : 5, headIndent: indent),
        ])
    }
}

/// Where a line may break: a command only between its words (RecoveryGuide.commandBreaks: after a space outside
/// quotes and $( … )); a sentence anywhere the system allows except after a slash, inside code (a path, a command
/// quoted in a sentence) and after a one-letter word.
final class LineBreaks: NSObject, NSLayoutManagerDelegate {
    /// Text that stays on one line when it can.
    static let together = NSAttributedString.Key("DoppioKeepTogether")
    /// Polish one-letter words, which typesetting never leaves at the end of a line ("…uruchom je w" / "Terminalu").
    private static let oneLetterWords = Set("aiouwzAIOUWZ".utf16)
    /// What may come before a word: a space, a line break, an opening bracket or quote.
    private static let beforeWord = Set(" \n(„“\"".utf16)

    private let command: Bool
    /// A command's own breaks, worked out once: its text does not change.
    private var commandBreaks: Set<Int>?

    init(command: Bool) {
        self.command = command
    }

    func layoutManager(_ layoutManager: NSLayoutManager, shouldBreakLineByWordBeforeCharacterAt charIndex: Int) -> Bool {
        guard let storage = layoutManager.textStorage, charIndex > 0, charIndex < storage.length else { return true }
        if command {
            let breaks = commandBreaks ?? RecoveryGuide.commandBreaks(storage.string)
            commandBreaks = breaks
            return breaks.contains(charIndex)
        }
        let string = storage.string as NSString
        let previous = string.character(at: charIndex - 1)
        if previous == 0x2F { return false }
        // Not after a one-letter word (a, i, o, u, w, z): it goes to the next line with the word after it.
        if previous == 0x20, charIndex >= 2, Self.oneLetterWords.contains(string.character(at: charIndex - 2)),
           charIndex == 2 || Self.beforeWord.contains(string.character(at: charIndex - 3)) {
            return false
        }
        let inside = storage.attribute(Self.together, at: charIndex - 1, effectiveRange: nil) != nil
            && storage.attribute(Self.together, at: charIndex, effectiveRange: nil) != nil
        return !inside
    }
}
