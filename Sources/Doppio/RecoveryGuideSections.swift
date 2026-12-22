// RecoveryGuideSections.swift: "Other situations": GroupLabel, SectionGroup and DisclosureRow, rows that open in place.
import AppKit

/// "Other situations": a heading for the rows under it.
final class GroupLabel: NSView, GuideBlock {
    private let label: GuideText

    override var isFlipped: Bool { true }

    init(_ label: GuideText) {
        self.label = label
        super.init(frame: .zero)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func fit(width: CGFloat) -> CGFloat {
        let height = label.fit(width: width - 12)
        label.frame = NSRect(x: 12, y: 0, width: width - 12, height: height)
        return height
    }
}

/// The guide's other sections in one rounded group, as System Settings shows a list: each a row that opens its
/// steps under it, in the same group.
final class SectionGroup: NSView, GuideBlock {
    struct Entry {
        let row: DisclosureRow
        let content: BlockStack
    }

    let entries: [Entry]
    private var separators: [CGFloat] = []

    override var isFlipped: Bool { true }

    init(entries: [Entry], onToggle: @escaping (Int) -> Void) {
        self.entries = entries
        super.init(frame: .zero)
        for (index, entry) in entries.enumerated() {
            entry.row.onToggle = { onToggle(index) }
            addSubview(entry.row)
            addSubview(entry.content)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var expanded: Set<Int> {
        get { Set(entries.indices.filter { entries[$0].row.expanded }) }
        set { for (index, entry) in entries.enumerated() { entry.row.expanded = newValue.contains(index) } }
    }

    static let rowHeight: CGFloat = 40
    static let inset: CGFloat = 16

    /// Lays the rows out as if every section were closed, without closing any (an open section's content keeps its
    /// frame and stays shown): only for measuring the opening height (RecoveryGuideView.height(width:closed:)), which
    /// lays the guide out again right after.
    var layoutClosed = false

    func fit(width: CGFloat) -> CGFloat {
        var y: CGFloat = 0
        separators = []
        for (index, entry) in entries.enumerated() {
            if index > 0 { separators.append(y) }
            entry.row.frame = NSRect(x: 0, y: y, width: width, height: Self.rowHeight)
            y += Self.rowHeight
            if layoutClosed { continue }
            entry.content.isHidden = !entry.row.expanded
            if entry.row.expanded {
                let inner = width - 2 * Self.inset
                let height = entry.content.fit(width: inner)
                entry.content.frame = NSRect(x: Self.inset, y: y + 2, width: inner, height: height)
                y += height + 2 + Self.inset
            }
        }
        needsDisplay = true
        return y
    }

    /// A section's row and, when open, its content with the space under it; in this view's coordinates.
    func rect(of index: Int) -> NSRect? {
        guard entries.indices.contains(index) else { return nil }
        let entry = entries[index]
        guard entry.row.expanded else { return entry.row.frame }
        return entry.row.frame.union(entry.content.frame.insetBy(dx: 0, dy: -Self.inset / 2))
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12)
        GuideLook.fill.setFill()
        path.fill()
        GuideLook.edge.setStroke()
        path.lineWidth = 1
        path.stroke()
        NSColor.separatorColor.setFill()
        for y in separators {
            NSRect(x: DisclosureRow.titleX, y: y - 0.5, width: bounds.width - DisclosureRow.titleX - 12, height: 1).fill()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// A row that opens and closes its section: the chevron, the section's symbol in a grey tile and its title. A click
/// anywhere on it, Space or → / ← when it has the focus, or VoiceOver's press toggles it; VoiceOver hears a
/// disclosure triangle with the title and whether it is open.
final class DisclosureRow: NSView {
    let title: String
    var onToggle: (() -> Void)?
    private let tile: SymbolTile
    private let label: NSTextField
    private var pressed = false {
        didSet { needsDisplay = true }
    }

    var expanded = false {
        didSet {
            guard expanded != oldValue else { return }
            needsDisplay = true
            NSAccessibility.post(element: self, notification: .valueChanged)
        }
    }

    static let titleX: CGFloat = 70

    override var isFlipped: Bool { true }

    init(title: String, symbol: String?) {
        self.title = title
        tile = SymbolTile(symbol: symbol, side: 24, symbolSize: 13, color: .systemGray)
        label = NSTextField(labelWithString: title)
        super.init(frame: .zero)
        label.font = .systemFont(ofSize: 13)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.setAccessibilityElement(false)
        addSubview(tile)
        addSubview(label)
        focusRingType = .exterior
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        let height = bounds.height
        tile.frame = NSRect(x: 34, y: ((height - 24) / 2).rounded(), width: 24, height: 24)
        let labelHeight = label.fittingSize.height
        label.frame = NSRect(x: Self.titleX, y: ((height - labelHeight) / 2).rounded(), width: bounds.width - Self.titleX - 12,
                             height: labelHeight)
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    /// The whole row takes the click (not its title or tile).
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        // A double click is one click: its second click would close what the first opened.
        guard event.clickCount < 2 else { return }
        pressed = true
        var inside = true
        while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            inside = bounds.contains(convert(next.locationInWindow, from: nil))
            pressed = inside
            if next.type == .leftMouseUp { break }
        }
        pressed = false
        if inside { toggle() }
    }

    private func toggle() {
        expanded.toggle()
        onToggle?()
    }

    // MARK: Keys: Tab reaches the row; Space toggles it, → opens it, ← closes it

    override var acceptsFirstResponder: Bool { GuideFocus.accepts }
    override var canBecomeKeyView: Bool { !isHiddenOrHasHiddenAncestor }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 49: toggle()                                   // Space
        case 124 where !expanded: toggle()                 // →
        case 123 where expanded: toggle()                  // ←
        default: super.keyDown(with: event)
        }
    }

    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 4), xRadius: 8, yRadius: 8).fill()
    }

    override func becomeFirstResponder() -> Bool {
        noteFocusRingMaskChanged()
        GuideFocus.reveal(self)
        return true
    }

    override func resignFirstResponder() -> Bool {
        noteFocusRingMaskChanged()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        if pressed {
            // Over the group's own quaternary fill: a step darker, so a click is seen.
            NSColor.secondarySystemFill.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 4), xRadius: 8, yRadius: 8).fill()
        }
        guard let chevron = NSImage(systemSymbolName: expanded ? "chevron.down" : "chevron.right", accessibilityDescription: "")?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold)) else { return }
        let size = chevron.size
        let rect = NSRect(x: (20 - size.width / 2).rounded(), y: ((bounds.height - size.height) / 2).rounded(),
                          width: size.width, height: size.height)
        RecoveryGuideView.draw(chevron, in: rect, color: GuideLook.secondaryText)
    }

    // MARK: VoiceOver

    override func isAccessibilityElement() -> Bool { true }
    override func isAccessibilityEnabled() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .disclosureTriangle }
    override func accessibilityChildren() -> [Any]? { [] }
    override func accessibilityLabel() -> String? { title }
    override func accessibilityValue() -> Any? { NSNumber(value: expanded ? 1 : 0) }
    override func isAccessibilityExpanded() -> Bool { expanded }
    override func accessibilityPerformPress() -> Bool {
        toggle()
        return true
    }
}
