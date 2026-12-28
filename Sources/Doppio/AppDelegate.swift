import AppKit
import DoppioCore
import DoppioMenu
import os

/// The menu-bar item and its menu. Left, right and Control-click open the same menu; the time window, the
/// recovery guide and alerts are the only things that activate the app.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let mock: Bool
    /// The language and formats, read once at launch.
    private let text: MenuText
    private var model: AppModel?
    private var menuController: MenuController?
    private var statusItem: NSStatusItem?
    private var lidWatcher: LidWatcher?
    private var quitting = false
    private var shownStatus: (icon: IconState, description: String, label: String)?
    private let alerts: Alerts
    private let limitPanel: LimitPanel
    private let guide: RecoveryGuideWindow
    private var observers: [NSObjectProtocol] = []
    private let log = Logger(subsystem: DoppioIDs.logSubsystem, category: "app")

    init(mock: Bool, text: MenuText) {
        self.mock = mock
        self.text = text
        alerts = Alerts(text: text)
        limitPanel = LimitPanel(text: text)
        guide = RecoveryGuideWindow(text: text)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // One Doppio per copy: a second launch of the same bundle quits at once. A copy elsewhere
        // (a build, the demo) never blocks the installed one.
        let bundle = Bundle.main.bundleURL.standardizedFileURL
        if !mock, NSRunningApplication.runningApplications(withBundleIdentifier: DoppioIDs.appBundleID)
            .contains(where: { $0.processIdentifier != getpid() && $0.bundleURL?.standardizedFileURL == bundle }) {
            NSApp.terminate(nil)
            return
        }
        let client: HelperClient = mock ? InProcessHelperClient.demo() : XPCHelperClient.system()
        let model = AppModel(client: client, text: text, isDemo: mock)
        self.model = model
        let controller = MenuController(text: text, content: { [unowned model] now in model.content(now: now) },
                                        perform: { [weak self] command in self?.perform(command) })
        controller.onOpen = { [weak model] in model?.markMenuOpened() }
        controller.onRefresh = { [weak self] content in self?.showStatus(content) }
        menuController = controller

        model.onVisualChange = { [weak self] in
            self?.menuController?.refresh()
            self?.limitPanel.refresh()
        }
        model.onAlert = { [weak self] content, origin in self?.showAlert(content, from: origin) }
        model.onAnnounce = { text, high in Self.announce(text, high: high) }
        model.onModeChanged = { [weak self] in self?.limitPanel.closeDroppingDraft() }

        limitPanel.context = { [weak model] in model?.limitContext }
        limitPanel.onCommit = { [weak model] time, done in model?.commitDraft(time, done: done) }
        limitPanel.onClosed = { [weak self] draft in
            if let draft { self?.model?.draft = draft }
            self?.windowClosed()
        }
        guide.onClosed = { [weak self] in self?.windowClosed() }
        guide.onAnnounce = { text in Self.announce(text, high: false) }

        NSApp.mainMenu = Self.hiddenMainMenu(text)
        // The menu is set once; the button has no target or action.
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.menu = controller.menu
        statusItem = item
        controller.refresh()
        observe()
        // The demo changes nothing on the Mac, the display included.
        if !mock { lidWatcher = LidWatcher { [weak self] in self?.lidClosed() } }
        client.start()
    }

    /// Every quit (the menu, ⌘Q, logout, Activity Monitor, a quit event) turns Stay Awake off first;
    /// otherwise the daemon would keep it for the 120 s lease.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, model.endsModeOnQuit else { return .terminateNow }
        if quitting { return .terminateLater }
        quitting = true
        model.endModeForQuit { NSApp.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    /// Launching Doppio again (Finder, Spotlight) opens the menu at the icon, or at the pointer when the
    /// system or the notch hides the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // A run-loop timer, not a main-queue block: performClick blocks while the menu tracks.
        let timer = Timer(timeInterval: 0, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.openMenu() } }
        RunLoop.main.add(timer, forMode: .default)
        return false
    }

    /// performClick only when the icon can be seen: isVisible says nothing about the notch, and performClick
    /// opens the menu even for a button whose window is not visible. Otherwise, or when performClick opened
    /// nothing, the menu opens at the pointer.
    private func openMenu() {
        guard let statusItem, let controller = menuController, !controller.isOpen else { return }
        let opened = controller.openCount
        if statusItem.isVisible, statusItem.button?.window?.occlusionState.contains(.visible) == true {
            statusItem.button?.performClick(nil)
        }
        if controller.openCount == opened {
            controller.menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }

    // MARK: Commands, windows, alerts

    private func perform(_ command: MenuCommand) {
        switch command {
        case .showLimitWindow:
            guard let model else { return }
            limitPanel.show(start: model.limitWindowStart())
        case .showRecoveryGuide:
            guide.show()
        default:
            model?.perform(command)
        }
    }

    private func showAlert(_ content: AlertContent, from origin: CommandOrigin) {
        let sheetWindow = origin == .limitWindow ? limitPanel.window : nil
        alerts.show(content, sheetOn: sheetWindow, guide: { [weak self] in self?.guide.show() },
                    closed: { [weak self] in self?.windowClosed() })
    }

    /// Back to the app the owner was in once no Doppio window is left.
    private func windowClosed() {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, NSApp.isActive, self.limitPanel.window == nil, !self.guide.isVisible,
                      !self.alerts.isShowing else { return }
                NSApp.hide(nil)
            }
        }
    }

    private static func announce(_ text: String, high: Bool) {
        let priority: NSAccessibilityPriorityLevel = high ? .high : .medium
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: priority.rawValue])
    }

    /// The icon, its tooltip and its VoiceOver label, set only when they change.
    private func showStatus(_ content: MenuContent) {
        guard let button = statusItem?.button,
              shownStatus?.icon != content.icon || shownStatus?.description != content.statusDescription
                || shownStatus?.label != content.statusAccessibilityLabel else { return }
        shownStatus = (content.icon, content.statusDescription, content.statusAccessibilityLabel)
        StatusIcon.apply(to: button, icon: content.icon, description: content.statusDescription,
                         accessibilityLabel: content.statusAccessibilityLabel)
    }

    // MARK: The Mac

    private func observe() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.willSleepNotification) { $0.model?.noteWillSleep() }
        observe(workspace, NSWorkspace.didWakeNotification) { $0.model?.noteDidWake() }
        // "until 7:30 AM tomorrow" becomes "until 7:30 AM" at midnight.
        observe(.default, .NSCalendarDayChanged) { $0.menuController?.refresh() }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ action: @escaping @MainActor (AppDelegate) -> Void) {
        observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self)
            }
        })
    }

    /// The lid closed with Stay Awake on: the display would stay lit, and the session unlocked, until
    /// its own timer. `pmset displaysleepnow` (no root needed) turns it off at once.
    private func lidClosed() {
        guard let model, model.isNoSleep, model.link == .ready else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["displaysleepnow"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let log = self.log
        process.terminationHandler = { finished in
            if finished.terminationStatus != 0 {
                log.error("pmset displaysleepnow failed: \(finished.terminationStatus)")
            }
        }
        do {
            try process.run()
        } catch {
            log.error("pmset displaysleepnow did not start: \(error.localizedDescription)")
        }
    }

    /// An LSUIElement app shows no main menu, but its shortcuts work while a Doppio window is active.
    private static func hiddenMainMenu(_ text: MenuText) -> NSMenu {
        let main = NSMenu()
        let app = NSMenu()
        app.addItem(withTitle: text.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let file = NSMenu(title: text.fileMenu)
        file.addItem(withTitle: text.close, action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let edit = NSMenu(title: text.editMenu)
        edit.addItem(withTitle: text.copy, action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: text.selectAll, action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        for submenu in [app, file, edit] {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }
        return main
    }
}
