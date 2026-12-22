import AppKit
import DoppioMenu
import SwiftUI

/// The status menu: a live header, then commands. Every item is built once and changed in place (title,
/// image, badge, subtitle, enabled, state), so nothing is rebuilt while the menu tracks.
///
/// While the menu is open, rows never appear or disappear: a row shown or hidden above the highlighted one
/// leaves the highlight drawn on the wrong row (macOS 26.7). A row that should go is disabled until the menu
/// closes; a row that should come waits for the next opening. For the same reason the mode command is one item
/// whose title, image and command change ("Turn On…" / "Turn Off…"), and so is the limit submenu's parent.
@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    let menu = NSMenu()
    /// The header view, also rendered by `--snapshot`.
    let header: HeaderHostingView
    /// The root menu is open (menuWillOpen … menuDidClose).
    private(set) var isOpen = false
    /// How many times the root menu opened; reopening checks whether performClick opened it.
    private(set) var openCount = 0
    /// Called in menuWillOpen, before the content is refreshed (the icon's dot goes off).
    var onOpen: (() -> Void)?
    /// Every refresh, with the content (the status item follows it).
    var onRefresh: ((MenuContent) -> Void)?

    private let text: MenuText
    private let contentAt: (Date) -> MenuContent
    private let perform: (MenuCommand) -> Void
    private let headerModel: HeaderModel
    private let headerItem = NSMenuItem()
    private let restoreItem = NSMenuItem()
    private let copyItem = NSMenuItem()
    private let hideItem = NSMenuItem()
    private let problemSeparator = NSMenuItem.separator()
    private let modeItem = NSMenuItem()
    private let limitItem = NSMenuItem()
    private let guideItem = NSMenuItem()
    private let quitItem: NSMenuItem
    private let submenu = NSMenu()
    private let extendItem = NSMenuItem()
    private let noLimitItem = NSMenuItem()
    private let submenuSeparator = NSMenuItem.separator()
    /// One item per preset of the content (MenuText.presetHours).
    private let presetItems: [NSMenuItem]
    private let customItem = NSMenuItem()
    private var commands: [ObjectIdentifier: MenuCommand] = [:]
    private var imageNames: [ObjectIdentifier: String] = [:]
    private var accessibilityLabels: [ObjectIdentifier: String] = [:]
    private var timer: Timer?

    /// `text`: the language, also of the structure dump; `contentAt`: the content at a moment; `perform`: what a
    /// chosen item does.
    init(text: MenuText, content contentAt: @escaping (Date) -> MenuContent, perform: @escaping (MenuCommand) -> Void) {
        self.text = text
        self.contentAt = contentAt
        self.perform = perform
        quitItem = NSMenuItem(title: text.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let first = contentAt(Date())
        presetItems = first.submenu.presets.map { _ in NSMenuItem() }
        headerModel = HeaderModel(first.header)
        var report: ((CGFloat) -> Void)?
        header = HeaderHostingView(rootView: StatusHeaderView(model: headerModel) { report?($0) })
        super.init()
        report = { [weak self] height in MainActor.assumeIsolated { self?.headerNeeds(height) } }
        build()
        apply(first)
    }

    // MARK: Building

    private func build() {
        menu.autoenablesItems = false
        menu.delegate = self
        submenu.autoenablesItems = false

        header.frame = NSRect(x: 0, y: 0, width: HeaderMetrics.width, height: header.fittingSize.height)
        headerItem.view = header
        headerItem.isEnabled = false
        menu.addItem(headerItem)
        menu.addItem(.separator())
        for item in [restoreItem, copyItem, hideItem] { addCommand(item, to: menu) }
        menu.addItem(problemSeparator)
        addCommand(modeItem, to: menu)
        limitItem.submenu = submenu
        menu.addItem(limitItem)
        menu.addItem(.separator())
        addCommand(guideItem, to: menu)
        quitItem.keyEquivalentModifierMask = .command
        menu.addItem(quitItem)

        for item in [extendItem, noLimitItem] { addCommand(item, to: submenu) }
        submenu.addItem(submenuSeparator)
        for item in presetItems { addCommand(item, to: submenu) }
        submenu.addItem(.separator())
        addCommand(customItem, to: submenu)
    }

    private func addCommand(_ item: NSMenuItem, to menu: NSMenu) {
        item.target = self
        item.action = #selector(chosen(_:))
        menu.addItem(item)
    }

    @objc private func chosen(_ sender: NSMenuItem) {
        guard let command = commands[ObjectIdentifier(sender)] else { return }
        perform(command)
    }

    // MARK: Refreshing

    /// Applies the content at `now` and hands it to onRefresh.
    @discardableResult
    func refresh(now: Date = Date()) -> MenuContent {
        let content = contentAt(now)
        apply(content)
        onRefresh?(content)
        return content
    }

    private func apply(_ c: MenuContent) {
        // VoiceOver reads the header from the same model (HeaderHostingView).
        if headerModel.header != c.header { headerModel.header = c.header }
        set(restoreItem, c.restoreSleep)
        set(copyItem, c.copyCommand)
        set(hideItem, c.hideNotice)
        setHidden(problemSeparator, c.problemSeparatorHidden)
        set(modeItem, c.mode)
        set(limitItem, c.limit)
        if !isOpen, submenu.showsStateColumn != c.submenu.showsStateColumn {
            submenu.showsStateColumn = c.submenu.showsStateColumn
        }
        set(extendItem, c.submenu.extend)
        set(noLimitItem, c.submenu.noLimit)
        setHidden(submenuSeparator, c.submenu.topSeparatorHidden)
        for (item, preset) in zip(presetItems, c.submenu.presets) { set(item, preset) }
        set(customItem, c.submenu.custom)
        set(guideItem, c.recoveryGuide)
        set(quitItem, c.quit)
    }

    private func set(_ item: NSMenuItem, _ c: MenuItemContent) {
        let id = ObjectIdentifier(item)
        if item.title != c.title { item.title = c.title }
        // A subtitle changes the row's height: like a row coming or going, it waits for the menu to close.
        if !isOpen, item.subtitle != c.subtitle { item.subtitle = c.subtitle }
        let badgeChanged = item.badge?.stringValue != c.badge
        if badgeChanged { item.badge = c.badge.map { NSMenuItemBadge(string: $0) } }
        setImage(item, c.image)
        setHidden(item, c.hidden)
        // A row that should go while the menu is open stays, disabled.
        let enabled = c.enabled && !(c.hidden && !item.isHidden)
        if item.isEnabled != enabled { item.isEnabled = enabled }
        let state: NSControl.StateValue = c.checked ? .on : .off
        if item.state != state { item.state = state }
        // AppKit reads a badge as "title, badge" but does not refresh a custom label: set it again.
        if badgeChanged || accessibilityLabels[id] != c.accessibilityLabel {
            if c.accessibilityLabel != nil || accessibilityLabels[id] != nil { item.setAccessibilityLabel(c.accessibilityLabel) }
            accessibilityLabels[id] = c.accessibilityLabel
        }
        if item.action == #selector(chosen(_:)) { commands[id] = c.command }
    }

    private func setHidden(_ item: NSMenuItem, _ hidden: Bool) {
        if !isOpen, item.isHidden != hidden { item.isHidden = hidden }
    }

    /// The item images are decoration (macOS 27 tends to hide them); the titles carry the meaning.
    private func setImage(_ item: NSMenuItem, _ image: MenuItemContent.Image?) {
        let id = ObjectIdentifier(item)
        let name: String? = switch image {
        case .symbol(let symbol): symbol
        case .startCup: "StatusIcon.start"
        case .stopCup: "StatusIcon.stop"
        case nil: nil
        }
        // No image of our own: terminate: gets AppKit's Quit symbol, which must stay.
        guard imageNames[id] != name else { return }
        imageNames[id] = name
        item.image = switch image {
        case .symbol(let symbol): NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        case .startCup: StatusIcon.menuImage(steaming: true)
        case .stopCup: StatusIcon.menuImage(steaming: false)
        case nil: nil
        }
    }

    /// SwiftUI reports the height the header needs; the item view follows on the next main-queue turn
    /// (outside SwiftUI's layout pass). An open menu's window grows or shrinks and keeps its top edge.
    private func headerNeeds(_ height: CGFloat) {
        let needed = ceil(height)
        guard abs(needed - header.frame.height) > 0.5 else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, abs(needed - self.header.frame.height) > 0.5 else { return }
                self.header.setFrameSize(NSSize(width: HeaderMetrics.width, height: needed))
            }
        }
    }

    // MARK: NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        // Only the root menu, once per opening: reading a closed submenu's accessibility opens it, too.
        guard menu === self.menu, !isOpen else { return }
        openCount += 1
        onOpen?()
        refresh()
        isOpen = true
        // A run-loop timer in .common fires while the menu tracks: countdown, badges, grace period.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === self.menu, isOpen else { return }
        isOpen = false
        timer?.invalidate()
        timer = nil
        // Rows that came or went while the menu was open.
        refresh()
    }
}

// MARK: - --snapshot

extension MenuController {
    /// The menu's structure as AppKit holds it: every item with its image, title, subtitle, badge, key
    /// equivalent, state, enabled, hidden, command and VoiceOver label; submenus indented. In the UI language.
    func structureDump() -> String {
        menu.update()
        var lines: [String] = []
        let size = header.frame.size
        let view = text.language.pick(pl: "widok statusu", en: "status view")
        let enabled = headerItem.isEnabled ? text.language.pick(pl: "aktywny", en: "enabled")
            : text.language.pick(pl: "nieaktywny", en: "disabled")
        lines.append("  [\(view) \(Int(size.width))×\(Int(size.height)) pt, \(enabled)]"
            + "   VoiceOver: \(text.language.quoted(header.accessibilityValue() as? String ?? ""))")
        for item in menu.items.dropFirst() { dump(item, indent: "    ", into: &lines) }
        return lines.joined(separator: "\n")
    }

    private func dump(_ item: NSMenuItem, indent: String, into lines: inout [String]) {
        let hidden = item.isHidden ? "   " + text.language.pick(pl: "(ukryte)", en: "(hidden)") : ""
        guard !item.isSeparatorItem else {
            lines.append(String(indent.dropLast(2)) + "──────" + hidden)
            return
        }
        var line = String(indent.dropLast(2)) + (item.state == .on ? "✓ " : "  ")
        if let name = imageNames[ObjectIdentifier(item)] ?? item.image.flatMap(Self.imageName) { line += "[\(name)] " }
        line += item.title
        if let subtitle = item.subtitle { line += " / \(subtitle)" }
        if let badge = item.badge?.stringValue { line += "   «\(badge)»" }
        if !item.keyEquivalent.isEmpty {
            line += "   " + (item.keyEquivalentModifierMask.contains(.command) ? "⌘" : "") + item.keyEquivalent.uppercased()
        }
        if item.submenu != nil { line += "   ▸" }
        if !item.isEnabled { line += "   " + text.language.pick(pl: "(wyszarzone)", en: "(disabled)") }
        line += hidden
        if let command = commands[ObjectIdentifier(item)] {
            line += "   → \(command.dumpName(text.language))"
        } else if let action = item.action, item.submenu == nil, action != #selector(chosen(_:)) {
            line += "   → \(NSStringFromSelector(action))"
        }
        if let label = accessibilityLabels[ObjectIdentifier(item)] { line += "   VoiceOver: \(text.language.quoted(label))" }
        lines.append(line)
        if let submenu = item.submenu {
            if submenu.showsStateColumn {
                lines.append(indent + "  " + text.language.pick(pl: "(kolumna zaznaczenia)", en: "(state column)"))
            }
            for child in submenu.items { dump(child, indent: indent + "      ", into: &lines) }
        }
    }
}

extension MenuController {
    /// An image's name, or the symbol AppKit drew it from (the automatic Quit image has no name).
    fileprivate static func imageName(_ image: NSImage) -> String? {
        if let name = image.name() { return name }
        let text = String(describing: image)
        guard let start = text.range(of: "symbol = ")?.upperBound else { return nil }
        return String(text[start...].prefix { $0 != ">" && $0 != " " })
    }
}

extension Language {
    /// A developer text of `--snapshot` in this language (never shown in the app).
    func pick(pl: String, en: String) -> String {
        switch self {
        case .en: en
        case .pl: pl
        }
    }

    /// A quotation in this language's quotation marks: „…” / “…”.
    func quoted(_ text: String) -> String { pick(pl: "„\(text)”", en: "“\(text)”") }
}

private extension MenuCommand {
    func dumpName(_ language: Language) -> String {
        func minutes(_ duration: TimeInterval?) -> String {
            duration.map { "\(Int($0 / 60)) min" } ?? language.pick(pl: "bez limitu", en: "no time limit")
        }
        return switch self {
        case .start(let duration): "start(\(minutes(duration)))"
        case .stop: "stop"
        case .setLimit(let duration): "setLimit(\(minutes(duration)))"
        case .extendLimit: "extendLimit"
        case .removeLimit: "removeLimit"
        case .dismissNotice: "dismissNotice"
        case .restoreForeignFlag: "restoreForeignFlag"
        case .copyRecoveryCommand: "copyRecoveryCommand"
        case .showLimitWindow: "showLimitWindow"
        case .showRecoveryGuide: "showRecoveryGuide"
        }
    }
}
