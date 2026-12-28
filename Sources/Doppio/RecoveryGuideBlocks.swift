// RecoveryGuideBlocks.swift: GuideBlock and the blocks the page stacks: HeroHeader, StepNumber, StepList, BlockStack.
import AppKit

/// A part of the guide that knows its height at a width and places its own subviews.
@MainActor
protocol GuideBlock: NSView {
    func fit(width: CGFloat) -> CGFloat
}

/// The first aid's head: a tile with its symbol, the question, and the sentence before the command.
final class HeroHeader: NSView, GuideBlock {
    private let tile: SymbolTile
    private let texts: [GuideText]

    override var isFlipped: Bool { true }

    init(symbol: String, title: GuideText?, subtitle: GuideText?) {
        tile = SymbolTile(symbol: symbol, side: Self.tileSide, symbolSize: 24, color: .systemOrange)
        texts = [title, subtitle].compactMap { $0 }
        super.init(frame: .zero)
        addSubview(tile)
        texts.forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    static let tileSide: CGFloat = 44

    func fit(width: CGFloat) -> CGFloat {
        let side = Self.tileSide
        let x = side + 14
        let textWidth = width - x
        let heights = texts.map { $0.fit(width: textWidth) }
        let total = heights.reduce(0, +) + CGFloat(max(0, texts.count - 1)) * 4
        // Text no taller than the tile sits in its middle; taller text starts at the tile's top.
        var y = max(0, ((side - total) / 2).rounded())
        for (view, height) in zip(texts, heights) {
            view.frame = NSRect(x: x, y: y, width: textWidth, height: height)
            y += height + 4
        }
        tile.frame = NSRect(x: 0, y: 0, width: side, height: side)
        return max(side, total)
    }
}

/// A step's number: the SF Symbol "1.circle.fill"; VoiceOver reads it as "1." before the step.
final class StepNumber: NSView {
    private let number: Int
    private let image: NSImage?

    init(_ number: Int, numbered: Bool) {
        self.number = numbered ? number : 0
        let name = numbered && (0...50).contains(number) ? "\(number).circle.fill" : "circle.fill"
        let size: CGFloat = numbered ? 16 : 6
        image = NSImage(systemSymbolName: name, accessibilityDescription: "")?
            .withSymbolConfiguration(.init(pointSize: size, weight: .regular))
        super.init(frame: NSRect(origin: .zero, size: image?.size ?? NSSize(width: 18, height: 18)))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: NSSize { image?.size ?? NSSize(width: 18, height: 18) }

    override func draw(_ dirtyRect: NSRect) {
        guard let image else { return }
        RecoveryGuideView.draw(image, in: NSRect(origin: .zero, size: image.size), color: GuideLook.secondaryText)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func isAccessibilityElement() -> Bool { number > 0 }
    override func accessibilityRole() -> NSAccessibility.Role? { .staticText }
    override func accessibilityValue() -> Any? { "\(number)." }
}

/// Numbered steps (or bullets): the number in a circle, the step's blocks beside it; the first step may carry a
/// button (Open Terminal) at its right.
final class StepList: NSView, GuideBlock {
    private let items: [BlockStack]
    private let marks: [StepNumber]
    private let accessory: NSButton?

    override var isFlipped: Bool { true }

    init(items: [BlockStack], start: Int, numbered: Bool, accessory: NSButton?) {
        self.items = items
        self.accessory = accessory
        marks = items.indices.map { StepNumber(start + $0, numbered: numbered) }
        super.init(frame: .zero)
        // In reading order: the number, the step, and after the first step its button.
        for (index, (mark, item)) in zip(marks, items).enumerated() {
            addSubview(mark)
            addSubview(item)
            if index == 0, let accessory { addSubview(accessory) }
            item.firstText?.copyPrefix = numbered ? "\(start + index). " : "• "
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    static let column: CGFloat = 28

    func fit(width: CGFloat) -> CGFloat {
        var y: CGFloat = 0
        for (index, (mark, item)) in zip(marks, items).enumerated() {
            if index > 0 { y += 8 }
            var itemWidth = width - Self.column
            var accessorySize = NSSize.zero
            // The button's right edge lines up with the copy buttons' (CommandBox.buttonInset), 16 pt from the step.
            let inset = CommandBox.buttonInset
            if index == 0, let accessory {
                accessorySize = accessory.fittingSize
                itemWidth -= accessorySize.width + inset + 16
            }
            let height = item.fit(width: itemWidth)
            item.frame = NSRect(x: Self.column, y: y, width: itemWidth, height: height)
            let line = item.firstText?.firstLineHeight ?? 16
            let markSize = mark.intrinsicContentSize
            mark.frame = NSRect(x: 0, y: y + ((line - markSize.height) / 2).rounded(), width: markSize.width,
                                height: markSize.height)
            var rowHeight = height
            if index == 0, let accessory {
                let top = y + ((line - accessorySize.height) / 2).rounded()
                accessory.frame = NSRect(x: width - inset - accessorySize.width, y: top, width: accessorySize.width,
                                         height: accessorySize.height)
                // The button, centred on the first line, may reach into the 8 pt under the step, not past it: the
                // steps keep one rhythm.
                rowHeight = max(height, accessory.frame.maxY - y - 8)
            }
            y += rowHeight
        }
        return y
    }
}

/// Blocks one under another (a step's, a section's).
final class BlockStack: NSView, GuideBlock {
    private let blocks: [GuideBlock]

    override var isFlipped: Bool { true }

    init(_ blocks: [GuideBlock]) {
        self.blocks = blocks
        super.init(frame: .zero)
        blocks.forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var firstText: GuideText? { blocks.first as? GuideText }

    func fit(width: CGFloat) -> CGFloat {
        var y: CGFloat = 0
        var previous: GuideBlock?
        for block in blocks {
            if let previous { y += Self.gap(after: previous, before: block) }
            let height = block.fit(width: width)
            block.frame = NSRect(x: 0, y: y, width: width, height: height)
            y += height
            previous = block
        }
        return y
    }

    static func gap(after: GuideBlock, before: GuideBlock) -> CGFloat {
        switch (after, before) {
        case (_, let text as GuideText) where text.style == .subheading: 18
        case (let text as GuideText, _) where text.style == .subheading: 6
        case (_, is CommandBox): 6
        case (is CommandBox, _): 12
        default: 8
        }
    }
}
