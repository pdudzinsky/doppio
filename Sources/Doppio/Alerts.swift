import AppKit
import DoppioMenu

/// The alert after an explicit command failed (refused, conflict, no answer in 10 s). At most one at a time;
/// a sheet on the time window when the command came from there, a modal alert otherwise.
@MainActor
final class Alerts {
    private let text: MenuText
    private(set) var isShowing = false

    init(text: MenuText) {
        self.text = text
    }

    /// `guide`: the owner chose "Recovery Guide"; `closed`: any other way out, also a sheet that its window
    /// ended (LimitPanel ends a sheet before it closes).
    func show(_ content: AlertContent, sheetOn window: NSWindow?, guide: @escaping @MainActor () -> Void,
              closed: @escaping @MainActor () -> Void) {
        guard !isShowing else { return }
        isShowing = true
        let alert = Self.make(content, text)
        let finish: @MainActor (NSApplication.ModalResponse) -> Void = { [weak self] response in
            self?.isShowing = false
            if response == .alertSecondButtonReturn { guide() } else { closed() }
        }
        if let window, window.isVisible {
            NSApp.activate()
            alert.beginSheetModal(for: window) { response in MainActor.assumeIsolated { finish(response) } }
            return
        }
        // show() runs in a main-queue block (the client's reply, the runner's time limit). runModal started from
        // a block would hold the serial main queue for as long as the alert is up: no states, no link, no lid,
        // no timers on it. A run-loop timer in the default mode starts it outside any block, and only after an
        // open menu has closed (the menu tracks in another mode).
        let timer = Timer(timeInterval: 0, repeats: false) { _ in
            MainActor.assumeIsolated {
                NSApp.activate()
                finish(alert.runModal())
            }
        }
        RunLoop.main.add(timer, forMode: .default)
    }

    /// The alert itself: warning style with the app's icon, "OK" (Return) and maybe "Recovery Guide".
    static func make(_ content: AlertContent, _ text: MenuText) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.icon = NSApp.applicationIconImage
        alert.messageText = content.title
        alert.informativeText = content.text
        alert.addButton(withTitle: text.ok)
        if content.offersGuide { alert.addButton(withTitle: text.recoveryGuide) }
        return alert
    }
}
