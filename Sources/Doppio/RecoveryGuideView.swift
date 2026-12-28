// RecoveryGuideView.swift: RecoveryGuideView, the guide's page: building, layout, sections, copying, selection.
import AppKit
import DoppioMenu

/// The recovery guide's content, top to bottom: the first aid (its question, the recovery command in a large box
/// with the default Copy button, its steps with Open Terminal beside the first) and under it "Other situations", the
/// guide's other sections as rows that open in place. Laid out by hand from the parsed RECOVERY.md: each block knows
/// its height at a width.
///
/// The text is selectable block by block; ⌘A selects the whole guide as it is shown and ⌘C then copies all of it (⌘C
/// with one block's selection copies that). Every command has its own copy button, which copies exactly the command
/// and says so for a moment ("Copied") and to VoiceOver. Tab goes through the copy buttons, Open Terminal and the
/// rows; Return copies the recovery command, from a text too. Nothing here runs a command; Open Terminal only opens
/// Terminal.
@MainActor
final class RecoveryGuideView: NSView, NSTextViewDelegate {
    /// VoiceOver announcements.
    var onAnnounce: ((String) -> Void)?
    /// Where the copy buttons and ⌘C put text: the general pasteboard, a private one for `--snapshot`.
    var pasteboard: NSPasteboard = .general
    /// How long a copy button says "Copied"; nil keeps it (for `--snapshot`).
    var copiedFor: TimeInterval? = 2

    private let text: MenuText
    private var blocks: [GuideBlock] = []
    private var group: SectionGroup?
    private var texts: [GuideText] = []
    private(set) var copyButtons: [CopyButton] = []
    private(set) var firstAidButton: CopyButton?
    private var copiedButton: CopyButton?
    private var revert: DispatchWorkItem?
    private var allSelected = false
    private var adjustingSelection = false

    override var isFlipped: Bool { true }

    /// `markdown` nil: the guide is missing from the bundle, and the view says so (with the recovery command).
    init(markdown: String?, text: MenuText) {
        self.text = text
        super.init(frame: NSRect(x: 0, y: 0, width: RecoveryGuideWindow.defaultWidth, height: 400))
        build(markdown.map(RecoveryGuide.parse))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Building

    private func build(_ guide: RecoveryGuide?) {
        var list: [GuideBlock] = []
        if let guide, !guide.sections.isEmpty || !guide.intro.isEmpty {
            list += views(for: guide.intro)
            if let firstAid = guide.sections.first { list += firstAidViews(firstAid) }
            let others = guide.sections.dropFirst()
            if !others.isEmpty {
                list.append(GroupLabel(guideText(text.otherSituations, style: .groupLabel)))
                let group = SectionGroup(entries: others.map { section in
                    SectionGroup.Entry(row: DisclosureRow(title: RecoveryGuide.plain(section.heading), symbol: section.symbol),
                                       content: BlockStack(views(for: section.blocks)))
                }, onToggle: { [weak self] index in self?.toggled(index) })
                self.group = group
                list.append(group)
            }
        } else {
            // The guide is missing: what to do, in one sentence (its command on one line), with the command to copy.
            let sentence = NSMutableAttributedString(attributedString: GuideText.attributed([.text(text.guideMissing)], style: .body))
            let command = (sentence.string as NSString).range(of: MenuText.recoveryCommand)
            if command.location != NSNotFound { sentence.addAttribute(LineBreaks.together, value: true, range: command) }
            list.append(HeroHeader(symbol: "lifepreserver", title: nil, subtitle: guideText(sentence, style: .body)))
            list.append(commandBox(MenuText.recoveryCommand, prominent: true))
        }
        blocks = list
        list.forEach(addSubview)
    }

    /// The first section: its heading and first sentence as the head, its first command large, the rest as written.
    private func firstAidViews(_ section: RecoveryGuide.Section) -> [GuideBlock] {
        var rest = section.blocks
        // The command shown largest and copied by Return: RecoveryGuide.firstAidCommand (the same index), which the
        // tests check.
        var command: String?
        if let index = section.commandIndex, case .command(let found) = rest[index] {
            command = found
            rest.remove(at: index)
        }
        var subtitle: GuideText?
        if case .paragraph(let runs)? = section.blocks.first {
            subtitle = guideText(runs, style: .subtitle)
            rest.removeFirst()
        }
        var list: [GuideBlock] = [HeroHeader(symbol: section.symbol ?? "lifepreserver",
                                             title: guideText(section.heading, style: .title), subtitle: subtitle)]
        if let command { list.append(commandBox(command, prominent: true)) }
        return list + views(for: rest, opensTerminal: true)
    }

    /// Views for blocks; `opensTerminal`: the first numbered list gets Open Terminal beside its first step.
    private func views(for blocks: [RecoveryGuide.Block], opensTerminal: Bool = false) -> [GuideBlock] {
        var terminal = opensTerminal
        return blocks.map { block -> GuideBlock in
            switch block {
            case .paragraph(let runs):
                return guideText(runs, style: .body)
            case .heading(let runs):
                return guideText(runs, style: .subheading)
            case .command(let command):
                return commandBox(command, prominent: false)
            case .steps(let start, let items):
                let accessory = terminal ? terminalButton() : nil
                terminal = false
                return StepList(items: items.map { BlockStack(views(for: $0)) }, start: start, numbered: true,
                                accessory: accessory)
            case .bullets(let items):
                return StepList(items: items.map { BlockStack(views(for: $0)) }, start: 1, numbered: false, accessory: nil)
            case .text(let line):
                // Markdown the guide does not draw stays as it is written.
                return guideText([.text(line)], style: .raw)
            }
        }
    }

    private func guideText(_ runs: [RecoveryGuide.Inline], style: GuideText.Style) -> GuideText {
        guideText(GuideText.attributed(runs, style: style), style: style)
    }

    private func guideText(_ string: NSAttributedString, style: GuideText.Style) -> GuideText {
        let view = GuideText(string, style: style)
        view.delegate = self
        view.guide = self
        texts.append(view)
        return view
    }

    private func guideText(_ string: String, style: GuideText.Style) -> GuideText { guideText([.text(string)], style: style) }

    private func commandBox(_ command: String, prominent: Bool) -> CommandBox {
        let commandText = GuideText(GuideText.command(command, prominent: prominent), style: prominent ? .heroCommand : .command)
        commandText.delegate = self
        commandText.guide = self
        texts.append(commandText)
        let button = CopyButton(command: command, prominent: prominent, text: text)
        button.target = self
        button.action = #selector(copyCommand(_:))
        copyButtons.append(button)
        if prominent, firstAidButton == nil { firstAidButton = button }
        return CommandBox(text: commandText, button: button, prominent: prominent)
    }

    private func terminalButton() -> NSButton {
        let button = GuideButton(title: text.openTerminal, image: Self.symbol("apple.terminal", size: 13) ?? NSImage(),
                                 target: self, action: #selector(openTerminal(_:)))
        button.bezelStyle = .push
        button.imagePosition = .imageLeading
        button.imageHugsTitle = true
        return button
    }

    // MARK: Layout

    static let margin: CGFloat = 24
    static let top: CGFloat = 22
    static let bottom: CGFloat = 24

    /// The height of the whole guide at `width`, every block placed.
    @discardableResult
    func fit(width: CGFloat) -> CGFloat {
        let inner = width - 2 * Self.margin
        var y = Self.top
        var previous: GuideBlock?
        for block in blocks {
            if let previous { y += Self.gap(after: previous, before: block) }
            let height = block.fit(width: inner)
            block.frame = NSRect(x: Self.margin, y: y, width: inner, height: height)
            y += height
            previous = block
        }
        return y + Self.bottom
    }

    /// The space between two top-level blocks.
    static func gap(after: GuideBlock, before: GuideBlock) -> CGFloat {
        switch (after, before) {
        case (is HeroHeader, _): 16
        case (let box as CommandBox, _) where box.prominent: 18
        case (_, is GroupLabel): 26
        case (is GroupLabel, _): 8
        case (_, is CommandBox): 8
        default: 12
        }
    }

    /// Fills the clip view's width; as tall as the guide, at least as tall as the clip view.
    func relayout() {
        guard let clip = superview else { return }
        let height = fit(width: clip.bounds.width)
        setFrameSize(NSSize(width: clip.bounds.width, height: max(height, clip.bounds.height)))
        needsDisplay = true
        // Tab's order follows the layout. AppKit redoes the key view loop only when views are added or removed, not
        // when a section's views are hidden or moved, and it does not work it out when the window is shown with an
        // initialFirstResponder: without this, Tab from the focus as the window opens goes nowhere.
        window?.recalculateKeyViewLoop()
    }

    override func resize(withOldSuperviewSize oldSize: NSSize) {
        relayout()
    }

    /// The guide's height at `width`, its sections as they are (the window zooms to it) or, `closed`, every section
    /// closed (the window opens that tall). The rows stay as they are, so VoiceOver hears no section close and open
    /// again; the guide is laid out as it was afterwards.
    func height(width: CGFloat, closed: Bool = false) -> CGFloat {
        group?.layoutClosed = closed
        defer {
            group?.layoutClosed = false
            relayout()
        }
        return fit(width: width)
    }

    // MARK: Sections

    /// Opens or closes a section; one being opened comes into view.
    private func toggled(_ index: Int) {
        clearSelection()
        relayout()
        if group?.expanded.contains(index) == true { scrollSection(index) }
    }

    /// The other sections that are open (0 is the first after the first aid).
    var expanded: Set<Int> {
        get { group?.expanded ?? [] }
        set {
            group?.expanded = newValue
            relayout()
        }
    }

    var sectionCount: Int { group?.entries.count ?? 0 }

    /// A section in view: all of it when it fits (scrolled no more than needed), else from its row, which then
    /// sits at the top with a little of the row above. It slides there, so the reader sees where the row went.
    func scrollSection(_ index: Int) {
        guard let group, let scroll = enclosingScrollView, var rect = group.rect(of: index) else { return }
        rect = convert(rect, from: group)
        if index == group.entries.count - 1 { rect.size.height = bounds.maxY - rect.minY }
        let visible = scroll.contentView.bounds
        var y = visible.minY
        if rect.height + 8 > visible.height {
            y = rect.minY - 8
        } else if rect.maxY > visible.maxY {
            y = rect.maxY - visible.height
        } else if rect.minY < visible.minY {
            y = rect.minY - 8
        }
        scrollTo(y: y, animated: true)
    }

    /// `animated`: a quarter of a second, not with Reduce Motion and not for `--snapshot`.
    func scrollTo(y: CGFloat, animated: Bool = false) {
        guard let scroll = enclosingScrollView else { return }
        let limit = max(0, bounds.height - scroll.contentView.bounds.height)
        let origin = NSPoint(x: 0, y: min(max(0, y), limit))
        guard animated, !RecoveryGuideWindow.snapshotActive, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            scroll.contentView.scroll(to: origin)
            scroll.reflectScrolledClipView(scroll.contentView)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            scroll.contentView.animator().setBoundsOrigin(origin)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }

    func scrollToEnd() { scrollTo(y: .greatestFiniteMagnitude) }

    /// As the window opens: every section closed, at the top, nothing selected or copied.
    func reset() {
        group?.expanded = []
        clearSelection()
        endCopied()
        relayout()
        scrollTo(y: 0)
    }

    // MARK: Copying

    @objc private func copyCommand(_ sender: CopyButton) {
        pasteboard.clearContents()
        pasteboard.setString(sender.command, forType: .string)
        endCopied()
        sender.showsCopied = true
        copiedButton = sender
        onAnnounce?(text.copiedAnnouncement(sender.command))
        guard let copiedFor else { return }
        let revert = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.endCopied() } }
        self.revert = revert
        DispatchQueue.main.asyncAfter(deadline: .now() + copiedFor, execute: revert)
    }

    private func endCopied() {
        revert?.cancel()
        revert = nil
        copiedButton?.showsCopied = false
        copiedButton = nil
    }

    /// Opens Terminal and nothing else: no command, no script, no document.
    @objc private func openTerminal(_ sender: Any?) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else {
            NSSound.beep()
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Selection: one block at a time, or the whole guide with ⌘A

    private var shownTexts: [GuideText] { texts.filter { !$0.isHiddenOrHasHiddenAncestor } }

    func selectAllText() {
        adjustingSelection = true
        for view in shownTexts { view.setSelectedRange(NSRange(location: 0, length: (view.string as NSString).length)) }
        adjustingSelection = false
        allSelected = true
    }

    /// ⌘C after ⌘A: the whole guide as shown (a closed section by its title), as plain text, top to bottom; false
    /// when the selection is a block's own.
    func copyAll() -> Bool {
        guard allSelected else { return false }
        pasteboard.clearContents()
        pasteboard.setString(Self.lines(in: self).joined(separator: "\n"), forType: .string)
        return true
    }

    /// ⌘C with the focus outside the text (Tab moved it on, the selection stays): the one block's selection, as plain
    /// text; false when nothing is selected. A selection made with the pointer is one block's only.
    func copySelection() -> Bool {
        guard let view = texts.first(where: { $0.selectedRange().length > 0 }) else { return false }
        pasteboard.clearContents()
        pasteboard.setString((view.string as NSString).substring(with: view.selectedRange()), forType: .string)
        return true
    }

    private static func lines(in view: NSView) -> [String] {
        view.subviews.filter { !$0.isHidden }.flatMap { view -> [String] in
            switch view {
            case let text as GuideText: [text.copyPrefix + text.string]
            case let row as DisclosureRow: [row.title]
            default: lines(in: view)
            }
        }
    }

    var hasSelection: Bool { allSelected || texts.contains { $0.selectedRange().length > 0 } }

    func clearSelection() {
        adjustingSelection = true
        for view in texts { view.setSelectedRange(NSRange(location: 0, length: 0)) }
        adjustingSelection = false
        allSelected = false
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        // A selection made with the pointer is that block's alone; a click after ⌘A (only a caret left) ends the
        // whole guide's selection, as a click does anywhere in macOS.
        guard !adjustingSelection, let changed = notification.object as? GuideText,
              allSelected || changed.selectedRange().length > 0 else { return }
        adjustingSelection = true
        for view in texts where view !== changed { view.setSelectedRange(NSRange(location: 0, length: 0)) }
        adjustingSelection = false
        allSelected = false
    }

    /// Return in a text, which has the focus after a click in it, copies the recovery command as anywhere else in the
    /// window: the text would take it (insertNewline:) before the default button sees it.
    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard commandSelector == #selector(NSResponder.insertNewline(_:)), let firstAidButton else { return false }
        firstAidButton.performClick(nil)
        return true
    }
}

extension NSView {
    /// Every view of `type` under this one, in subview order (for `--snapshot`'s checks).
    func subviewsDeep<T: NSView>(_ type: T.Type) -> [T] {
        subviews.flatMap { view -> [T] in ((view as? T).map { [$0] } ?? []) + view.subviewsDeep(type) }
    }
}
