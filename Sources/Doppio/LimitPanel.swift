import AppKit
import DoppioCore
import DoppioMenu

/// "Until a Specific Time…": a small panel around one dial (LimitDial), in the system's own colours, title bar and
/// buttons. The chosen time means today, or tomorrow when it is less than a minute away, so a limit is always
/// between 1 minute and 24 hours.
/// "Cancel" (Esc, ⌘., ⌘W, the close button) closes without a command and keeps an edited value as the draft.
@MainActor
final class LimitPanel: NSObject, NSWindowDelegate {
    /// What the panel needs from the model.
    struct Context {
        var noSleep: Bool
        var deadline: Date?
        /// False while a command is in flight.
        var canCommit: Bool
    }

    /// Nil while the mode is unknown.
    var context: () -> Context? = { nil }
    var clock: () -> Date = Date.init
    /// The chosen time; the callback says whether it worked (then the panel closes).
    var onCommit: ((ClockTime, @escaping (Bool) -> Void) -> Void)?
    /// After the panel closed: the edited value to keep as the draft, or nil when nothing was edited.
    var onClosed: ((ClockTime?) -> Void)?

    private static let autosaveName = "DoppioLimitWindow"
    /// For `--snapshot` only: the panel and its dial draw as the key window of the active app (SnapshotLimitNSPanel,
    /// LimitDial.looksActive).
    static var snapshotActive = false
    private static let width: CGFloat = 380
    private static let margin: CGFloat = 20

    /// The words, and the locale and calendar of the dial.
    private let text: MenuText
    private var panel: NSPanel?
    private lazy var dial = LimitDial(text: text)
    private let current = NSTextField(labelWithString: "")
    private let currentDot = CurrentEndDot()
    private lazy var currentRow = NSStackView(views: [currentDot, current])
    private lazy var cancelButton = NSButton(title: text.cancel, target: self, action: #selector(cancel(_:)))
    private lazy var commitButton = NSButton(title: "", target: self, action: #selector(commit(_:)))
    /// The buttons sit under the dial, or under "Currently …" in "Change Time Limit".
    private var buttonsUnderDial: NSLayoutConstraint?
    private var buttonsUnderCurrent: NSLayoutConstraint?
    private var timer: Timer?
    private var edited = false
    private var placed = false

    init(text: MenuText) {
        self.text = text
        super.init()
    }

    var window: NSWindow? { panel?.isVisible == true ? panel : nil }

    /// Shows the panel (activating the app), or brings it to the front with its value.
    func show(start: ClockTime) {
        guard let context = context() else { return }
        let panel = self.panel ?? makePanel()
        let opening = !panel.isVisible
        if opening { configure(context, start: start) }
        refresh()
        if !placed {
            placed = true
            // The first time in the middle of the screen with the menu bar; later where the owner left it.
            if panel.setFrameUsingName(Self.autosaveName) {
                fit(panel)
                keepOnScreen(panel)
            } else if let screen = NSScreen.screens.first {
                let visible = screen.visibleFrame
                panel.setFrameOrigin(NSPoint(x: visible.midX - panel.frame.width / 2,
                                             y: visible.midY - panel.frame.height / 2))
            }
            panel.setFrameAutosaveName(Self.autosaveName)
        }
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(dial)
        if opening { dial.pour() }
        timer?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Title, button and value for one opening (also used by `--snapshot`, without showing the panel).
    func configure(_ context: Context, start: ClockTime) {
        let panel = self.panel ?? makePanel()
        panel.title = text.limitWindowTitle(noSleep: context.noSleep)
        commitButton.title = text.limitWindowCommit(noSleep: context.noSleep)
        currentRow.isHidden = !context.noSleep
        // The old place goes before the new one comes: never two tops for the buttons at once.
        (context.noSleep ? buttonsUnderDial : buttonsUnderCurrent)?.isActive = false
        (context.noSleep ? buttonsUnderCurrent : buttonsUnderDial)?.isActive = true
        dial.now = clock()
        dial.set(start)
        edited = false
        refreshTexts(context)
        fit(panel)
    }

    /// For `--snapshot`: keys typed into the dial after `configure`, to show the typing state.
    func simulateTyping(_ keys: String) {
        dial.simulateTyping(keys)
        edited = true
        refreshTexts(context())
    }

    /// The dial, the current end and the commit button; every second while the panel is open.
    func refresh() {
        guard panel?.isVisible == true else { return }
        refreshTexts(context())
    }

    /// The mode changed: the panel closes and the draft goes (the model drops it). An alert on the panel goes
    /// with it: it was about the mode that has just changed.
    func closeDroppingDraft() {
        guard panel?.isVisible == true else { return }
        edited = false
        closePanel()
    }

    /// For `--snapshot`: the panel's frame view, title bar included.
    var frameView: NSView? { panel?.contentView?.superview }

    // MARK: Internals

    /// Every close in code goes through here. A sheet (an alert) ends first: closed under a sheet, the panel
    /// keeps it attached without calling its handler (macOS 26.7), so Alerts would stay "showing" and turn every
    /// later alert away, and the old sheet would come back with the panel. Ended, it reports .stop to Alerts.
    private func closePanel() {
        guard let panel, panel.isVisible else { return }
        if let sheet = panel.attachedSheet { panel.endSheet(sheet) }
        panel.close()
    }

    /// The panel as tall as its content (without "Currently …" a row shorter), its top edge kept.
    private func fit(_ panel: NSPanel) {
        guard let content = panel.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let top = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
        panel.setContentSize(content.fittingSize)
        panel.setFrameTopLeftPoint(top)
    }

    /// A saved place may leave the window over a screen edge (another screen or window size): moves it back inside.
    private func keepOnScreen(_ panel: NSPanel) {
        guard let visible = (panel.screen ?? NSScreen.screens.first)?.visibleFrame else { return }
        var frame = panel.frame
        frame.origin.x = max(visible.minX, min(frame.minX, visible.maxX - frame.width))
        frame.origin.y = max(visible.minY, min(frame.minY, visible.maxY - frame.height))
        if frame != panel.frame { panel.setFrame(frame, display: false) }
    }

    private var value: ClockTime { dial.value }

    private func refreshTexts(_ context: Context?) {
        let now = clock()
        dial.now = now
        if let context, context.noSleep {
            current.stringValue = text.currentLimit(context.deadline, now: now)
            dial.currentEnd = context.deadline
        } else {
            dial.currentEnd = nil
        }
        // The dot is the marker's legend: only while the dial shows the marker.
        currentDot.isHidden = !dial.marksCurrentEnd
        commitButton.isEnabled = context?.canCommit ?? false
    }

    private func dialChanged(_ value: ClockTime) {
        edited = true
        refreshTexts(context())
    }

    @objc private func commit(_ sender: Any?) {
        guard let onCommit, context()?.canCommit == true else { return }
        onCommit(value) { [weak self] ok in
            guard let self else { return }
            if ok {
                self.edited = false
                // The mode change may have closed it already.
                self.closePanel()
            } else {
                self.refresh()
            }
        }
        refresh()
    }

    @objc fileprivate func cancel(_ sender: Any?) {
        closePanel()
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        let draft = edited ? value : nil
        edited = false
        onClosed?(draft)
    }

    private func makePanel() -> NSPanel {
        let frame = NSRect(x: 0, y: 0, width: Self.width, height: 440)
        let style: NSWindow.StyleMask = [.titled, .closable, .fullSizeContentView]
        let panel: LimitNSPanel = Self.snapshotActive
            ? SnapshotLimitNSPanel(contentRect: frame, styleMask: style, backing: .buffered, defer: true)
            : LimitNSPanel(contentRect: frame, styleMask: style, backing: .buffered, defer: true)
        panel.owner = self
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.delegate = self
        // The system's title bar, its title and its close button, on the window's background with no line under it.
        panel.titleVisibility = .visible
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        let titlebar = max(28, panel.frame.height - panel.contentLayoutRect.height)

        let content = LimitBackdrop()

        dial.onChange = { [weak self] value in self?.dialChanged(value) }
        dial.onReturn = { [weak self] in self?.commit(nil) }
        dial.onEscape = { [weak self] in self?.cancel(nil) }

        current.font = .systemFont(ofSize: 12)
        // With Increase Contrast the full label colour.
        current.textColor = NSColor(name: nil) { appearance in
            LimitLook(appearance).highContrast ? .labelColor : .secondaryLabelColor
        }
        currentDot.setAccessibilityElement(false)
        currentRow.spacing = 6
        currentRow.alignment = .centerY

        // The system's push buttons, large: Cancel, and the default button, which takes the accent colour while
        // the window is key.
        for button in [cancelButton, commitButton] {
            button.bezelStyle = .push
            button.controlSize = .large
        }
        cancelButton.keyEquivalent = "\u{1b}"
        commitButton.keyEquivalent = "\r"
        let buttons = NSStackView(views: [cancelButton, commitButton])
        buttons.distribution = .fillEqually
        buttons.spacing = 12

        for view in [dial, currentRow, buttons] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        // Spaces are measured from the ring, not from the dial's square (its pad belongs to the window).
        let ring = LimitDial.ringInset
        let underDial = buttons.topAnchor.constraint(equalTo: dial.bottomAnchor, constant: 22 - ring)
        let underCurrent = buttons.topAnchor.constraint(equalTo: currentRow.bottomAnchor, constant: 18)
        buttonsUnderDial = underDial
        buttonsUnderCurrent = underCurrent
        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: Self.width),
            dial.topAnchor.constraint(equalTo: content.topAnchor, constant: titlebar + 18 - ring),
            dial.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            dial.widthAnchor.constraint(equalToConstant: LimitDial.side),
            dial.heightAnchor.constraint(equalToConstant: LimitDial.side),
            currentRow.topAnchor.constraint(equalTo: dial.bottomAnchor, constant: 14 - ring),
            currentRow.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            currentDot.widthAnchor.constraint(equalToConstant: 9),
            currentDot.heightAnchor.constraint(equalToConstant: 9),
            buttons.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Self.margin),
            buttons.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Self.margin),
            buttons.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -Self.margin),
            underDial,
        ])
        panel.contentView = content
        panel.initialFirstResponder = dial
        // Tab: the dial, Cancel, the commit button (the buttons with Full Keyboard Access).
        dial.nextKeyView = cancelButton
        cancelButton.nextKeyView = commitButton
        commitButton.nextKeyView = dial
        self.panel = panel
        return panel
    }
}

/// ⌘. reaches the window as cancelOperation(_:); ⌘W, File ▸ Close and the close button as performClose(_:):
/// all of them are "Cancel".
private class LimitNSPanel: NSPanel {
    weak var owner: LimitPanel?

    override func cancelOperation(_ sender: Any?) {
        owner?.cancel(sender)
    }

    override func performClose(_ sender: Any?) {
        owner?.cancel(sender)
    }
}

/// For `--snapshot` only (LimitPanel.snapshotActive): the panel as macOS draws it while it is the key window of the
/// active app. AppKit asks the window for that look through methods it does not publish; the real app never makes
/// this class.
private final class SnapshotLimitNSPanel: LimitNSPanel {
    @objc func _hasActiveAppearance() -> Bool { true }
    @objc func hasKeyAppearance() -> Bool { true }
    @objc func _hasActiveControls() -> Bool { true }
}

/// The dot before "Currently …": the current end's marker on the dial, a hollow ring in the label colour.
private final class CurrentEndDot: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let width: CGFloat = LimitLook(effectiveAppearance).highContrast ? 2 : 1.5
        NSColor.labelColor.setStroke()
        let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: width / 2 + 0.25, dy: width / 2 + 0.25))
        ring.lineWidth = width
        ring.stroke()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
