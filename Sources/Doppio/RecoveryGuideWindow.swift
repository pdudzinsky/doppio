import AppKit
import DoppioMenu

/// "Recovery Guide": RECOVERY.md from the app bundle, read-only, in one window that opens on the first aid
/// (RecoveryGuideView). The bundle holds one guide per language (en.lproj, pl.lproj), and Bundle picks the one of the
/// UI language. The file is never opened through NSWorkspace: .md may open in an editor, and a file inside the app
/// bundle is not for editing (the installed bundle is root's and read-only anyway). The window reads nothing else and
/// asks nothing of the helper, so it works when the helper does not. The helper does not check the bundle's
/// signature; see SECURITY.md.
///
/// Esc, ⌘. and ⌘W close it; Return copies the recovery command (the default button), from a text too; Tab goes
/// through the copy buttons, Open Terminal and the section rows, scrolling each into view, and Space presses the one
/// with the focus; ⌘A selects the whole guide and ⌘C copies the selection. It opens as tall as the first aid and the
/// closed sections need, so nothing has to be scrolled before the first step. The green button zooms it (there is no
/// full screen): the maximum width and the guide's height, within the screen. Closed while zoomed, it opens again at
/// its size from before the zoom.
@MainActor
final class RecoveryGuideWindow: NSObject, NSWindowDelegate, NSMenuItemValidation {
    var onClosed: (() -> Void)?
    /// VoiceOver announcements (a command copied).
    var onAnnounce: ((String) -> Void)?

    /// For `--snapshot` only: the window draws as the key window of the active app (SnapshotGuideNSWindow).
    static var snapshotActive = false

    private static let autosaveName = "DoppioRecoveryGuide"
    static let defaultWidth: CGFloat = 680
    /// 540 pt: the narrowest window in which every command still wraps between its words only (the longest part
    /// that cannot break, "system /Library/LaunchDaemons/com.doppio.helper.plist", fits a line of its box).
    static let minimumSize = NSSize(width: 540, height: 360)
    /// 800 pt: the longest command fits one line beside its Copy; a wider window (zoomed, tiled) would only move the
    /// buttons away from their commands.
    static let maximumWidth: CGFloat = 800

    private let text: MenuText
    private let markdown: () -> String?
    private var window: NSWindow?
    private(set) var guideView: RecoveryGuideView?

    /// `markdown`: reads the guide when the window is first made; nil when it is missing from the bundle.
    init(text: MenuText, markdown: @escaping () -> String? = { RecoveryGuideWindow.bundledGuide() }) {
        self.text = text
        self.markdown = markdown
        super.init()
    }

    /// The guide of the UI language from the bundle, or nil when it is not there.
    nonisolated static func bundledGuide(bundle: Bundle = .main) -> String? {
        guard let url = bundle.url(forResource: "RECOVERY", withExtension: "md") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    var isVisible: Bool { window?.isVisible == true }

    /// Opens the guide on the first aid (every section closed), or brings it to the front as it is: also from the Dock,
    /// where a minimized window is not visible but still open.
    func show() {
        let window = self.window ?? makeWindow(loadFrame: Self.loadSavedFrame)
        self.window = window
        if !window.isVisible && !window.isMiniaturized {
            guideView?.reset()
            fitOnScreen(window)
            // No focus left from the last time: no ring, Tab starts again at the first Copy.
            window.makeFirstResponder(guideView)
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// A window with the guide at the default size, or at the frame from the last time that `loadFrame` puts back
    /// (restoreFrame). `--snapshot` passes none, or a stand-in: it must not store a frame.
    func makeWindow(loadFrame: ((NSWindow) -> Void)? = nil) -> NSWindow {
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
        let frame = NSRect(x: 0, y: 0, width: Self.defaultWidth, height: 600)
        let window: GuideNSWindow = Self.snapshotActive
            ? SnapshotGuideNSWindow(contentRect: frame, styleMask: style, backing: .buffered, defer: true)
            : GuideNSWindow(contentRect: frame, styleMask: style, backing: .buffered, defer: true)
        window.title = text.recoveryGuide
        window.contentMinSize = Self.minimumSize
        window.contentMaxSize = NSSize(width: Self.maximumWidth, height: .greatestFiniteMagnitude)
        // No full screen, where the guide would be a strip on a Space of its own: the green button zooms
        // (windowWillUseStandardFrame).
        window.collectionBehavior.insert(.fullScreenNone)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.autorecalculatesKeyViewLoop = true

        let guide = RecoveryGuideView(markdown: markdown(), text: text)
        guide.onAnnounce = { [weak self] text in self?.onAnnounce?(text) }
        guideView = guide
        let scroll = NSScrollView(frame: frame)
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = true
        scroll.backgroundColor = .windowBackgroundColor
        // The content starts under the title bar, not behind it: the top of the guide is where scrolling starts.
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsetsZero
        guide.autoresizingMask = [.width]
        scroll.documentView = guide
        window.contentView = scroll
        // Opens as tall as the first aid and the closed sections need: nothing to scroll.
        window.setContentSize(NSSize(width: Self.defaultWidth, height: openingHeight(width: Self.defaultWidth)))
        guide.relayout()
        // No focus ring at first (on the default button): the guide itself takes the focus; Tab starts at the first
        // aid's Copy, Return presses it.
        window.initialFirstResponder = guide
        if let loadFrame { restoreFrame(window, load: loadFrame) }
        return window
    }

    /// The frame AppKit saved under the autosave name, or the window centred the first time; AppKit saves the frame
    /// there from then on.
    private static func loadSavedFrame(_ window: NSWindow) {
        if !window.setFrameUsingName(autosaveName) { window.center() }
        // Puts a saved frame back once more, and makes the window's frame AppKit's frame to unzoom to.
        window.setFrameAutosaveName(autosaveName)
    }

    /// The content height that shows the first aid and every closed section, within the screen.
    private func openingHeight(width: CGFloat) -> CGFloat {
        let needed = ceil(guideView?.height(width: width, closed: true) ?? 600)
        let screen = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 900
        return min(max(needed, Self.minimumSize.height), screen - 80)
    }

    /// A smaller saved frame grows to the minimum width and to the closed guide's height; a larger one stays, no wider
    /// than the maximum. The window stays on its screen, its top-left corner where it was as far as the screen allows.
    private func fitOnScreen(_ window: NSWindow) {
        guard let visible = Self.visibleFrame(of: window) else { return }
        let content = window.contentRect(forFrameRect: window.frame)
        let width = min(max(content.width, Self.minimumSize.width), Self.maximumWidth)
        let height = max(content.height, openingHeight(width: width))
        var size = window.frame.size
        if width != content.width || height != content.height {
            size = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: width, height: height)).size
        }
        let frame = Self.place(size, topLeft: NSPoint(x: window.frame.minX, y: window.frame.maxY), in: visible)
        if frame != window.frame { window.setFrame(frame, display: false) }
    }

    /// The frame from the last time, put back by `load`, kept on its screen, within the minimum and maximum widths and
    /// at least as tall as the closed guide (fitOnScreen). The closed guide's zoomed frame (within AppKit's 10 pt;
    /// Doppio quit with the window zoomed) becomes the default size instead, its top-left corner kept within the
    /// screen; the green button zooms it. The test comes after fitOnScreen, which can grow or move a frame saved
    /// shorter or lower into the zoomed frame: AppKit keeps the frame as loaded to unzoom to, and the green button
    /// would only switch between the two.
    private func restoreFrame(_ window: NSWindow, load: (NSWindow) -> Void) {
        load(window)
        fitOnScreen(window)
        guard window.isZoomed, let visible = Self.visibleFrame(of: window) else { return }
        window.setFrame(defaultFrame(of: window, in: visible), display: false)
    }

    /// Zoom (the green button, or a double-click on the title bar where System Settings has it zoom). AppKit's default
    /// frame is the visible area of the screen it zooms on, cut to the maximum width at that screen's left edge;
    /// zoomedFrame places the window within that screen's whole visible area instead, so it keeps its place.
    func windowWillUseStandardFrame(_ window: NSWindow, defaultFrame newFrame: NSRect) -> NSRect {
        let screen = NSScreen.screens.first { $0.visibleFrame.contains(newFrame) } ?? window.screen
        return zoomedFrame(of: window, visible: screen?.visibleFrame ?? newFrame)
    }

    /// The zoomed frame within `visible` (a screen's visible area): the maximum width and the guide's height as it is,
    /// open sections too, no taller than the screen. The top-left corner stays, moved only as far as the screen needs;
    /// zooming again finds the same frame, so the window goes back to the size it had.
    func zoomedFrame(of window: NSWindow, visible: NSRect) -> NSRect {
        let width = min(Self.maximumWidth, window.contentRect(forFrameRect: visible).width)
        let height = max(ceil(guideView?.height(width: width) ?? 0), Self.minimumSize.height)
        let size = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: width, height: height)).size
        return Self.place(size, topLeft: NSPoint(x: window.frame.minX, y: window.frame.maxY), in: visible)
    }

    /// The green button where AppKit would keep the window's size within 10 pt and move each edge by 10 pt at most:
    /// once a zoomed window is dragged, or resized by hand by a few points, AppKit unzooms it to the zoomed frame at
    /// its new place. The window goes to the default size instead, its top-left corner kept within the screen. A frame
    /// of another size is AppKit's to go to (the zoomed frame, or the one it kept to unzoom to), also near a screen
    /// edge where every edge is within 10 pt of it.
    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool {
        let frame = window.frame
        guard abs(newFrame.minX - frame.minX) <= 10, abs(newFrame.maxX - frame.maxX) <= 10,
              abs(newFrame.minY - frame.minY) <= 10, abs(newFrame.maxY - frame.maxY) <= 10,
              abs(newFrame.width - frame.width) <= 10, abs(newFrame.height - frame.height) <= 10,
              let visible = Self.visibleFrame(of: window) else { return true }
        window.setFrame(defaultFrame(of: window, in: visible), display: true,
                        animate: window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        return false
    }

    /// The default size (the default width, as tall as the closed guide needs) at `window`'s top-left corner, within
    /// `visible`.
    private func defaultFrame(of window: NSWindow, in visible: NSRect) -> NSRect {
        let content = NSRect(x: 0, y: 0, width: Self.defaultWidth, height: openingHeight(width: Self.defaultWidth))
        return Self.place(window.frameRect(forContentRect: content).size,
                          topLeft: NSPoint(x: window.frame.minX, y: window.frame.maxY), in: visible)
    }

    /// A frame of `size` with its top-left corner at `topLeft`, no larger than `visible` and moved only as far as it
    /// needs to be inside it.
    private static func place(_ size: NSSize, topLeft: NSPoint, in visible: NSRect) -> NSRect {
        let width = min(size.width, visible.width)
        let height = min(size.height, visible.height)
        return NSRect(x: max(visible.minX, min(topLeft.x, visible.maxX - width)),
                      y: max(visible.minY, min(topLeft.y, visible.maxY) - height), width: width, height: height)
    }

    /// The visible area of the window's screen, or of the main (else the first) screen while the window is on none.
    private static func visibleFrame(of window: NSWindow) -> NSRect? {
        (window.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
    }

    /// Closed while zoomed, the window goes back to its frame from before the zoom, which AppKit saves: the zoomed
    /// frame fits the sections as they were, and the guide opens again on the first aid, every section closed (also
    /// after a restart). Once the window is off the screen, so with no animation.
    func windowWillClose(_ notification: Notification) {
        onClosed?()
        guard let window = notification.object as? NSWindow else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard !window.isVisible, window.isZoomed else { return }
                window.zoom(nil)
            }
        }
    }

    // MARK: ⌘A and ⌘C when no text has the focus (the window's delegate is in the responder chain)

    @objc func selectAll(_ sender: Any?) {
        guideView?.selectAllText()
    }

    @objc func copy(_ sender: Any?) {
        if guideView?.copyAll() != true, guideView?.copySelection() != true { NSSound.beep() }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(copy(_:)): guideView?.hasSelection == true
        default: true
        }
    }
}

/// Esc and ⌘. reach the window as cancelOperation(_:): they close it, as ⌘W and the close button do. Tab from a focus
/// that is not a stop of its own (the guide itself as the window opens, the window) starts at the first button,
/// Shift-Tab at the last row. In a text Tab is the text's own: AppKit goes on to the button after it (Shift-Tab: before
/// it), as in any read-only text.
class GuideNSWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }

    override func selectNextKeyView(_ sender: Any?) {
        guard let view = firstResponder as? NSView, view.canBecomeKeyView, view.nextValidKeyView != nil else {
            if let first = contentView?.nextValidKeyView { makeFirstResponder(first) }
            return
        }
        super.selectNextKeyView(sender)
    }

    override func selectPreviousKeyView(_ sender: Any?) {
        guard let view = firstResponder as? NSView, view.canBecomeKeyView, view.previousValidKeyView != nil else {
            if let last = contentView?.previousValidKeyView { makeFirstResponder(last) }
            return
        }
        super.selectPreviousKeyView(sender)
    }
}

/// For `--snapshot` only (RecoveryGuideWindow.snapshotActive): the window as macOS draws it while it is the key window
/// of the active app, its default button in the accent colour. AppKit asks the window for that look through methods
/// it does not publish; the real app never makes this class.
private final class SnapshotGuideNSWindow: GuideNSWindow {
    @objc func _hasActiveAppearance() -> Bool { true }
    @objc func hasKeyAppearance() -> Bool { true }
    @objc func _hasActiveControls() -> Bool { true }
}
