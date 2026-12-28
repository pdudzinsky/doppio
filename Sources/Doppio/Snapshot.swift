import AppKit
import DoppioCore
import DoppioMenu
import SwiftUI

/// `Doppio --snapshot DIR`: renders offscreen, without the menu bar or the helper, the status header of every
/// state in the light and the dark appearance, the status icons, the time window, the recovery guide and the
/// alerts, and writes menus.txt: the structure of the NSMenu that MenuController builds for every state. Everything
/// is in the language and formats the app started with (`-AppleLanguages '(en)'`, `-AppleLocale en_US`).
/// The states are fixed at Monday 14 December 2026, 15:08. Nothing here talks to the helper or changes the Mac.
@MainActor
final class SnapshotDelegate: NSObject, NSApplicationDelegate {
    private let directory: URL
    private let text: MenuText
    private let formats: Formats

    init(directory: URL, text: MenuText) {
        self.directory = directory
        self.text = text
        formats = Formats(locale: text.locale, calendar: text.calendar)
        super.init()
    }

    private var language: Language { text.language }
    private var calendar: Calendar { text.calendar }

    private func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)) ?? Date()
    }

    private var now: Date { date(14, 15, 8) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let moment = "\(formats.template("EEEEdMMMMy", now)), \(formats.time(now))"
        var dump = [
            language.pick(
                pl: "Doppio – struktura NSMenu zbudowanego przez MenuController dla każdego stanu (poniedziałek 14 grudnia 2026, 15:08).",
                en: "Doppio – the structure of the NSMenu that MenuController builds for every state (\(moment))."),
            language.pick(
                pl: "[nazwa] = obraz pozycji; Quit_app nadaje AppKit sam dla terminate:. → polecenie (MenuCommand) albo akcja.",
                en: "[name] = the item’s image; AppKit gives terminate: Quit_app by itself. → command (MenuCommand) or action."),
            language.pick(pl: "Ukryte pozycje są wypisane z dopiskiem (ukryte); menu ich nie pokazuje.",
                          en: "Hidden items are listed with (hidden); the menu does not show them."),
            "",
        ]
        for scenario in scenarios() {
            let content = MenuContent.make(scenario.input)
            let controller = MenuController(text: text, content: { _ in content }, perform: { _ in })
            for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                renderHeader(controller.header, appearance: appearance, to: "header-\(scenario.name)-\(suffix)")
            }
            dump.append("\(scenario.name) (\(scenario.note))")
            var status = language.pick(pl: "  ikona: ", en: "  icon: ") + content.icon.dumpText(language)
                + language.pick(pl: "; podpowiedź: ", en: "; tooltip: ") + language.quoted(content.statusDescription)
            // VoiceOver hears the status item's own label where it differs from the tooltip.
            if content.statusAccessibilityLabel != content.statusDescription {
                status += "; VoiceOver: " + language.quoted(content.statusAccessibilityLabel)
            }
            dump.append(status)
            dump.append(controller.structureDump())
            dump.append("")
        }
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(NSHostingView(rootView: IconSheet(language: language)), appearance: appearance, to: "icons-\(suffix)")
        }
        renderWindows()
        try? dump.joined(separator: "\n").write(to: directory.appendingPathComponent("menus.txt"), atomically: true, encoding: .utf8)
        print("Snapshots: \(directory.path)")
        NSApp.terminate(nil)
    }

    // MARK: States

    private struct Scenario {
        let name: String
        let note: String
        let input: MenuInput
    }

    private func scenarios() -> [Scenario] {
        func input(_ state: HelperState?, link: LinkView = .ready, demo: Bool = false, unread: Bool = false,
                   noticeAt: Date? = nil, limitEndedAt: Date? = nil, busySince: Date? = nil,
                   awaitingReply: Bool = false) -> MenuInput {
            MenuInput(state: state, link: link, isDemo: demo, noticeUnread: unread, noticeAt: noticeAt,
                      limitEndedAt: limitEndedAt, busySince: busySince, awaitingReply: awaitingReply || busySince != nil,
                      now: now, text: text)
        }
        func scenario(_ name: String, pl: String, en: String, _ input: MenuInput) -> Scenario {
            Scenario(name: name, note: language.pick(pl: pl, en: en), input: input)
        }
        let until1850 = date(14, 18, 50)
        let low = HelperState.EnableBlocker.batteryBelowEnable(percent: 22, requiredPercent: 25)
        let time = formats.time
        return [
            scenario("1-normal", pl: "tryb normalny, bateria 82 %", en: "Stay Awake is off, battery 82%", input(normal())),
            scenario("2-start", pl: "„Włącz z limitem ›”: presety z godziną końca",
                     en: "“Turn On with Time Limit ›”: presets with their end times", input(normal())),
            scenario("3-active-unlimited", pl: "bez uśpienia, bez limitu, na baterii",
                     en: "Stay Awake, no time limit, on battery", input(noSleep())),
            scenario("4-active-limit", pl: "do 18:50, zostały 3 godz. 42 min",
                     en: "until \(time(until1850)), 3 hr 42 min remaining",
                     input(noSleep(until: until1850, battery(64, tte: 600)))),
            scenario("5-blocked", pl: "bateria 22 %: włączenie wymaga 25 %", en: "battery 22%: Stay Awake needs 25%",
                     input(normal(battery(22), blocker: low))),
            scenario("6-ended", pl: "strażnik zakończył tryb o 14:31; kropka do otwarcia menu",
                     en: "a guard ended Stay Awake at \(time(date(14, 14, 31))); the dot until the menu opens",
                     input(normal(battery(19), notice: .guardTrip(.batteryLow(percent: 19, limitPercent: 20)),
                                  blocker: .batteryBelowEnable(percent: 19, requiredPercent: 25)),
                           unread: true, noticeAt: date(14, 14, 31))),
            scenario("7-helper-missing", pl: "pomocnik nie działa (po 10 s), stan nieznany",
                     en: "the helper isn’t running (after 10 s), the status is unknown",
                     input(nil, link: .problem(.notRunning))),
            scenario("x1-connecting", pl: "łączenie z pomocnikiem (do 10 s)", en: "connecting to the helper (up to 10 s)",
                     input(nil, link: .connecting)),
            scenario("x2-custom-time", pl: "pod oknem „Włącz z limitem” (window-x2-limit.png)",
                     en: "under the “Turn On with Time Limit” window (window-x2-limit.png)", input(normal())),
            scenario("x3-change-limit", pl: "„Zmień limit ›” z limitem: „Przedłuż o godzinę”",
                     en: "“Change Time Limit ›” with a time limit: “Extend by 1 Hour”",
                     input(noSleep(until: until1850, battery(64, tte: 600)))),
            scenario("x4-custom-time-change", pl: "pod oknem „Zmień limit” na jutro (window-x4-limit-change.png)",
                     en: "under the “Change Time Limit” window, set to tomorrow (window-x4-limit-change.png)",
                     input(noSleep(until: until1850, battery(64, tte: 600)))),
            scenario("x5-battery-first", pl: "bateria zakończy tryb przed limitem",
                     en: "the battery ends Stay Awake before the time limit",
                     input(noSleep(until: until1850, battery(45, tte: 166)))),
            scenario("x6-foreign-flag", pl: "uśpienie wyłączył inny program", en: "another app turned off sleep",
                     input(normal(foreign: true, blocker: .foreignFlag))),
            scenario("extra-demo", pl: "--mock-helper: znacznik trybu demonstracyjnego", en: "--mock-helper: the demo mode marker",
                     input(normal(), demo: true)),
            scenario("extra-busy", pl: "polecenie czeka na pomocnika dłużej niż 1 s",
                     en: "a command has waited for the helper for more than 1 s",
                     input(noSleep(until: until1850, battery(64, tte: 600)), busySince: now.addingTimeInterval(-3))),
            scenario("extra-awaiting-reply",
                     pl: "„Włącz” bez odpowiedzi po 10 s: menu znów aktywne, „Zakończ” nadal wyłączy tryb",
                     en: "“Turn On” without a response after 10 s: the menu works again, “Quit” still turns off Stay Awake",
                     input(normal(), awaitingReply: true)),
            scenario("extra-limit-ended", pl: "limit minął o 14:50, bez kropki",
                     en: "the time limit ended at \(time(date(14, 14, 50))), no dot",
                     input(normal(), limitEndedAt: date(14, 14, 50))),
            scenario("extra-no-control", pl: "brak kontroli nad uśpieniem (flagControlOK false)",
                     en: "Doppio can’t control sleep (flagControlOK false)", input(normal(control: false))),
            scenario("extra-other-version", pl: "pomocnik innej wersji (od razu)", en: "a helper of another version (at once)",
                     input(nil, link: .problem(.otherVersion))),
        ]
    }

    // MARK: Windows

    private func renderWindows() {
        // The time window as the owner sees it: the key window of the active app.
        LimitPanel.snapshotActive = true
        func limitPanel(noSleep: Bool, deadline: Date? = nil, canCommit: Bool = true, start: ClockTime) -> LimitPanel {
            let panel = LimitPanel(text: text)
            panel.clock = { [now] in now }
            panel.configure(LimitPanel.Context(noSleep: noSleep, deadline: deadline, canCommit: canCommit), start: start)
            return panel
        }
        // "Turn On with Time Limit" until 18:50 today.
        let panel = limitPanel(noSleep: false, start: ClockTime(hour: 18, minute: 50))
        renderFrame(of: panel.frameView, appearance: .aqua, to: "window-x2-limit")
        renderFrame(of: panel.frameView, appearance: .darkAqua, to: "window-x2-limit-dark")
        // "Change Time Limit" from 18:50 today to 07:30 tomorrow; with Increase Contrast; as VoiceOver meets it.
        let change = limitPanel(noSleep: true, deadline: date(14, 18, 50), start: ClockTime(hour: 7, minute: 30))
        renderFrame(of: change.frameView, appearance: .aqua, to: "window-x4-limit-change")
        renderFrame(of: change.frameView, appearance: .darkAqua, to: "window-x4-limit-change-dark")
        // Doppio's own drawing as with Increase Contrast (AppKit's title bar and buttons, and the system colours
        // themselves, stay as without it).
        LimitLook.snapshotContrast = true
        renderFrame(of: change.frameView, appearance: .aqua, to: "window-x8-limit-change-contrast")
        renderFrame(of: change.frameView, appearance: .darkAqua, to: "window-x8-limit-change-contrast-dark")
        LimitLook.snapshotContrast = false
        let spoken = [language.pick(pl: "Okno „Zmień limit” tak, jak je widzi VoiceOver: rola, etykieta, wartość, opis wartości, pomoc.",
                                    en: "The “Change Time Limit” window as VoiceOver meets it: role, label, value, value description, help."),
                      ""] + accessibilityLines(change.frameView?.window)
        try? (spoken.joined(separator: "\n") + "\n")
            .write(to: directory.appendingPathComponent("window-x4-limit-change-accessibility.txt"), atomically: true, encoding: .utf8)
        // The dial almost a whole turn round (the end just before now, tomorrow), with no current limit.
        let wrap = limitPanel(noSleep: true, start: ClockTime(hour: 14, minute: 45))
        renderFrame(of: wrap.frameView, appearance: .aqua, to: "window-x8-limit-wrap")
        renderFrame(of: wrap.frameView, appearance: .darkAqua, to: "window-x8-limit-wrap-dark")
        // The earliest end the keys reach (Home): 15:10, in 2 minutes, the handle next to now.
        let soon = limitPanel(noSleep: false, start: MenuText.windowEarliest(now: now, calendar: calendar))
        renderFrame(of: soon.frameView, appearance: .aqua, to: "window-x8-limit-soon")
        // "9", "3" typed: the minute still to type (and an AM/PM that Doppio chose) dim; a command in flight.
        let typing = limitPanel(noSleep: false, canCommit: false, start: ClockTime(hour: 18, minute: 50))
        typing.simulateTyping("93")
        renderFrame(of: typing.frameView, appearance: .darkAqua, to: "window-x8-limit-typing-busy-dark")

        renderGuide()

        let blocked = HelperState(mode: .normal, deadline: nil, baseVersion: 3, notice: nil, foreignFlag: false, flagControlOK: true,
                                  enableBlocker: .batteryBelowEnable(percent: 22, requiredPercent: 25),
                                  power: PowerSnapshot(onBattery: true, batteryPercent: 22))
        let refusal = HelperReply(outcome: .refused, refusal: blocked.enableBlocker.map(HelperReply.Refusal.blocked),
                                  state: blocked)
        for (name, content) in [("alert-x7-refused", text.alert(.enable, .reply(refusal))),
                                ("alert-x7-no-answer", text.alert(.disable, .noAnswer))] {
            guard let content else { continue }
            let alert = Alerts.make(content, text)
            alert.layout()
            renderFrame(of: alert.window.contentView?.superview, appearance: .aqua, to: name)
        }
    }

    // MARK: The recovery guide

    /// The guide as it opens (every section closed), each other section open, all of them open at the end, the first
    /// aid's command just copied, ⌘A, Increase Contrast, zoomed, the smallest window and the missing guide; what
    /// VoiceOver meets; and the interaction checks: what every copy button puts on the pasteboard (a private one: the
    /// Mac's clipboard stays as it is), the rows through VoiceOver and the keys, the Tab order with each stop in view
    /// (in the smallest window too), Return and Space, ⌘A and ⌘C, Esc. No check presses Open Terminal.
    private func renderGuide() {
        RecoveryGuideWindow.snapshotActive = true
        defer { RecoveryGuideWindow.snapshotActive = false }
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.doppio.snapshot.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let recovery = RecoveryGuideWindow(text: text)
        let window = recovery.makeWindow()
        guard let guide = recovery.guideView, let frame = window.contentView?.superview else { return }
        guide.pasteboard = pasteboard
        guide.copiedFor = nil
        func both(_ name: String) {
            renderFrame(of: frame, appearance: .aqua, to: name)
            renderFrame(of: frame, appearance: .darkAqua, to: name + "-dark")
        }
        let size = window.contentRect(forFrameRect: window.frame).size
        let minimum = RecoveryGuideWindow.minimumSize
        var spoken = [language.pick(pl: "Instrukcja awaryjna tak, jak ją widzi VoiceOver: rola, etykieta, wartość.",
                                    en: "The Recovery Guide as VoiceOver meets it: role, label, value."),
                      language.pick(pl: "Okno: \(Int(size.width)) × \(Int(size.height)) pt, najmniej \(Int(minimum.width)) × \(Int(minimum.height)) pt.",
                                    en: "Window: \(Int(size.width)) × \(Int(size.height)) pt, at least \(Int(minimum.width)) × \(Int(minimum.height)) pt."),
                      "", language.pick(pl: "Jak się otwiera (sekcje zwinięte):", en: "As it opens (sections closed):"), ""]
        // As it opens.
        both("window-x9-recovery")
        spoken += accessibilityLines(window)
        // Each other section open, brought into view as a click leaves it.
        let names = ["helper", "save", "stop", "logs"]
        for index in 0..<guide.sectionCount {
            guide.reset()
            guide.expanded = [index]
            guide.scrollSection(index)
            let name = "window-x9-recovery-open-" + (index < names.count ? names[index] : "\(index + 1)")
            index == 2 ? both(name) : renderFrame(of: frame, appearance: .aqua, to: name)
        }
        // Everything open, at the end.
        guide.reset()
        guide.expanded = Set(0..<guide.sectionCount)
        guide.scrollToEnd()
        both("window-x9-recovery-end")
        spoken += ["", language.pick(pl: "Wszystkie sekcje otwarte:", en: "Every section open:"), ""] + accessibilityLines(window)
        var checks = guideChecks(window: window, guide: guide, pasteboard: pasteboard)
        // ⌘A: the whole guide as shown.
        guide.reset()
        guide.selectAllText()
        both("window-x9-recovery-select-all")
        // The first aid's command just copied.
        guide.reset()
        guide.firstAidButton?.performClick(nil)
        both("window-x9-recovery-copied")
        // Doppio's own drawing as with Increase Contrast.
        guide.reset()
        LimitLook.snapshotContrast = true
        both("window-x9-recovery-contrast")
        guide.expanded = [2]
        guide.scrollSection(2)
        renderFrame(of: frame, appearance: .darkAqua, to: "window-x9-recovery-contrast-open-stop-dark")
        LimitLook.snapshotContrast = false
        // Zoomed (the green button), every section closed.
        checks += zoomChecks(recovery: recovery, window: window, guide: guide)
        renderFrame(of: frame, appearance: .aqua, to: "window-x9-recovery-zoom")
        // The smallest window: closed, then with the longest commands open, then everything open at the end.
        window.setContentSize(minimum)
        guide.reset()
        renderFrame(of: frame, appearance: .aqua, to: "window-x9-recovery-min")
        guide.expanded = [2]
        guide.scrollSection(2)
        renderFrame(of: frame, appearance: .aqua, to: "window-x9-recovery-min-open-stop")
        // The longest command (bootstrap) in the middle of the smallest window: it wraps between its words only.
        if let longest = guide.copyButtons.filter({ !$0.isHiddenOrHasHiddenAncestor }).max(by: { $0.command.count < $1.command.count }),
           let box = longest.superview, let visible = guide.enclosingScrollView?.contentView.bounds {
            let rect = guide.convert(box.bounds, from: box)
            guide.scrollTo(y: (rect.midY - visible.height / 2).rounded())
        }
        renderFrame(of: frame, appearance: .aqua, to: "window-x9-recovery-min-wrap")
        guide.reset()
        guide.expanded = Set(0..<guide.sectionCount)
        guide.scrollToEnd()
        renderFrame(of: frame, appearance: .aqua, to: "window-x9-recovery-min-end")
        checks += wrapChecks(guide, size: language.pick(pl: "najmniejsze okno", en: "the smallest window"))
        // Tab in the smallest window: every stop scrolled into view, the sections closed and open.
        checks += ["", language.pick(pl: "Tab w najmniejszym oknie", en: "Tab in the smallest window")]
            + tabChecks(window: window, guide: guide)
        // The guide missing from the bundle.
        let missing = RecoveryGuideWindow(text: text, markdown: { nil })
        let missingWindow = missing.makeWindow()
        missing.guideView?.pasteboard = pasteboard
        renderFrame(of: missingWindow.contentView?.superview, appearance: .aqua, to: "window-x9-recovery-missing")
        renderFrame(of: missingWindow.contentView?.superview, appearance: .darkAqua, to: "window-x9-recovery-missing-dark")
        pasteboard.clearContents()
        missing.guideView?.firstAidButton?.performClick(nil)
        let fallback = pasteboard.string(forType: .string)
        checks += ["", language.pick(pl: "Brak instrukcji: przycisk „Kopiuj”", en: "Guide missing: the Copy button"),
                   mark(fallback == MenuText.recoveryCommand) + (fallback.map { "[\($0)]" } ?? "-")]
        // Esc closes the window (the same path as ⌘W and the close button).
        let closing = RecoveryGuideWindow(text: text)
        let closingWindow = closing.makeWindow()
        var closed = false
        closing.onClosed = { closed = true }
        closingWindow.cancelOperation(nil)
        checks += ["", language.pick(pl: "Esc zamyka okno", en: "Esc closes the window"), mark(closed)]
        try? (checks.joined(separator: "\n") + "\n")
            .write(to: directory.appendingPathComponent("window-x9-recovery-interaction.txt"), atomically: true, encoding: .utf8)
        try? (spoken.joined(separator: "\n") + "\n")
            .write(to: directory.appendingPathComponent("window-x9-recovery-accessibility.txt"), atomically: true, encoding: .utf8)
        withExtendedLifetime((recovery, missing, closing)) {}
    }

    private func mark(_ ok: Bool) -> String { ok ? "OK  " : "BAD " }

    private static func key(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = [],
                            in window: NSWindow) -> NSEvent? {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber,
                         context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false,
                         keyCode: code)
    }

    /// Tab (Shift-Tab) as the key reaches the window. Nothing here works out the key view loop: the window keeps it.
    private static func tab(_ window: NSWindow, back: Bool = false) {
        if let event = key(48, back ? "\u{19}" : "\t", back ? .shift : [], in: window) { window.sendEvent(event) }
    }

    /// A Tab stop as the checks list it: a copy button by what VoiceOver hears, a row by its title in brackets.
    private func stopName(_ responder: NSResponder?) -> String {
        guard let responder else { return "-" }
        return switch responder {
        case let button as CopyButton: button.accessibilityLabel() ?? button.title
        case let row as DisclosureRow: "[\(row.title)]"
        case let button as NSButton: button.title
        default: "\(type(of: responder))"
        }
    }

    /// Tab from the focus as the window opens through every stop and back to the first, the sections closed, then all
    /// open: each stop once, top to bottom, and each in view (scrolled to) while it has the focus.
    private func tabChecks(window: NSWindow, guide: RecoveryGuideView) -> [String] {
        guard let clip = guide.enclosingScrollView?.contentView else { return [] }
        var lines: [String] = []
        for open in [false, true] {
            guide.reset()
            if open { guide.expanded = Set(0..<guide.sectionCount) }
            window.makeFirstResponder(window.initialFirstResponder)
            lines += ["", open ? language.pick(pl: "Tab, wszystkie sekcje otwarte:", en: "Tab, every section open:")
                               : language.pick(pl: "Tab, sekcje zwinięte:", en: "Tab, sections closed:"), ""]
            var seen: [ObjectIdentifier] = []
            var shown = 0
            for _ in 0..<100 {
                Self.tab(window)
                guard let current = window.firstResponder as? NSView, !seen.contains(ObjectIdentifier(current)) else { break }
                seen.append(ObjectIdentifier(current))
                let inView = clip.bounds.contains(guide.convert(current.bounds, from: current))
                if inView { shown += 1 }
                lines.append("  " + stopName(current) + (inView ? "" : language.pick(pl: " (poza widokiem)", en: " (out of view)")))
            }
            let expected = guide.subviewsDeep(GuideButton.self).filter { !$0.isHiddenOrHasHiddenAncestor }.count
                + guide.subviewsDeep(DisclosureRow.self).count
            lines.append(mark(seen.count == expected) + language.pick(pl: "\(seen.count) z \(expected)", en: "\(seen.count) of \(expected)"))
            lines.append(mark(!seen.isEmpty && shown == seen.count)
                         + language.pick(pl: "fokus w widoku: \(shown) z \(seen.count)", en: "focus in view: \(shown) of \(seen.count)"))
        }
        guide.reset()
        window.makeFirstResponder(nil)
        return lines
    }

    /// The green button zooms (no full screen): the maximum width and the guide's height, every section open (no
    /// taller than the screen) and closed; the top-left corner stays where the screen allows and moves only as far as
    /// it needs (above the top, past the left edge, near the right edge); zooming again finds the same frame, so it
    /// goes back. A visible area of 1440 × 875 (about a 1440 × 900 screen under its menu bar) stands in for this Mac's:
    /// the same results on every Mac. First AppKit's own zoom on this Mac's screens (appKitZoomChecks). Leaves the
    /// window zoomed on the stand-in, every section closed, scrolled to the top.
    private func zoomChecks(recovery: RecoveryGuideWindow, window: NSWindow, guide: RecoveryGuideView) -> [String] {
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 875)
        let behavior = window.collectionBehavior
        var lines = ["", language.pick(pl: "Zielony przycisk powiększa okno (bez pełnego ekranu)",
                                       en: "The green button zooms the window (no full screen)"),
                     mark(behavior.contains(.fullScreenNone) && !behavior.contains(.fullScreenPrimary))
                         + language.pick(pl: "pełny ekran wyłączony", en: "full screen off")]
        lines += appKitZoomChecks(recovery: recovery, window: window, guide: guide)
        // Every section open: as tall as the visible area, moved up to its top. Closed: a top above the area comes
        // down to it, a left edge past it moves right to it, near the right edge the window moves left only as far as
        // that needs, elsewhere it stays. The last case leaves the window as the zoom render shows it.
        let cases: [(open: Bool, corner: NSPoint, x: CGFloat, top: CGFloat)] = [
            (true, NSPoint(x: 500, y: 800), 500, 875), (false, NSPoint(x: 500, y: 900), 500, 875),
            (false, NSPoint(x: -100, y: 800), 0, 800), (false, NSPoint(x: 900, y: 800), 640, 800),
            (false, NSPoint(x: 500, y: 800), 500, 800),
        ]
        for (open, corner, x, top) in cases {
            guide.reset()
            if open { guide.expanded = Set(0..<guide.sectionCount) }
            window.setContentSize(NSSize(width: RecoveryGuideWindow.defaultWidth, height: 500))
            window.setFrameTopLeftPoint(corner)
            let zoomed = recovery.zoomedFrame(of: window, visible: visible)
            window.setFrame(zoomed, display: false)
            let again = recovery.zoomedFrame(of: window, visible: visible)
            let content = window.contentRect(forFrameRect: zoomed).size
            let needed = ceil(guide.height(width: content.width))
            let fits = open ? zoomed.height == visible.height && needed > content.height : content.height == needed
            lines.append(mark(content.width == RecoveryGuideWindow.maximumWidth && fits && zoomed.minX == x && zoomed.maxY == top
                              && visible.contains(zoomed) && again == zoomed)
                         + (open ? language.pick(pl: "wszystkie sekcje otwarte: ", en: "every section open: ")
                                 : language.pick(pl: "sekcje zwinięte: ", en: "sections closed: "))
                         + "\(Int(content.width)) × \(Int(content.height)) pt"
                         + language.pick(pl: ", treść \(Int(needed)) pt", en: ", content \(Int(needed)) pt")
                         + ", x \(Int(zoomed.minX)), " + language.pick(pl: "góra", en: "top") + " \(Int(zoomed.maxY))")
        }
        guide.reset()
        return lines
    }

    /// AppKit's own zoom on this Mac's screens, as the green button calls it (the window's delegate included); only OK
    /// or BAD. A visible area under about 780 pt high has no room for some of the frames, and their lines show BAD
    /// there. Every section closed unless a line says otherwise:
    /// - to the frame zoomedFrame works out, and back to the frame it started from;
    /// - zoomed, then dragged, or resized by hand by 6 pt, or dragged with every section open (also with the focus on
    ///   a Copy in one): a click gives the default size at the window's top-left corner, the sections and the focus as
    ///   they were;
    /// - not zoomed near the bottom of the screen, every edge within 10 pt of the zoomed frame: a click zooms, a
    ///   second goes back;
    /// - zoomed with every section open, then closed: back to the frame from before the zoom;
    /// - after a restart, a window made as show() makes it, a stand-in putting the saved frame back: one saved zoomed
    ///   opens at the default size, then zooms and goes back, and so does one saved 30 pt shorter than the guide is
    ///   now, which fitOnScreen grows into the zoomed frame; one saved 100 pt lower, partly below the visible area,
    ///   which it moves up into the zoomed frame, opens at the default size at the bottom; one wider than the maximum
    ///   or narrower than the minimum opens within them; any other frame opens as saved;
    /// - on every display: zoomed there, then dragged, a click gives the default size there.
    /// AppKit's _saveZoomInFrame stands in for the end of a drag, of a resize by hand and of setFrameAutosaveName,
    /// which make the window's frame AppKit's frame to unzoom to: a method AppKit does not publish, as for
    /// SnapshotGuideNSWindow; without it those lines show BAD.
    private func appKitZoomChecks(recovery: RecoveryGuideWindow, window: NSWindow, guide: RecoveryGuideView) -> [String] {
        guard let visible = (window.screen ?? NSScreen.main)?.visibleFrame else {
            return [mark(false) + language.pick(pl: "brak ekranu", en: "no screen")]
        }
        let saveZoomIn = Selector(("_saveZoomInFrame"))
        func saveZoomInFrame(_ window: NSWindow) -> Bool {
            guard window.responds(to: saveZoomIn) else { return false }
            window.perform(saveZoomIn)
            return true
        }
        func topLeft(_ frame: NSRect) -> NSPoint { NSPoint(x: frame.minX, y: frame.maxY) }
        // New windows (with `loadFrame`, made as show() makes them), each kept with its delegate: a window holds it
        // weakly.
        var made: [RecoveryGuideWindow] = []
        func newWindow(loadFrame: ((NSWindow) -> Void)? = nil) -> NSWindow {
            let guideWindow = RecoveryGuideWindow(text: text)
            made.append(guideWindow)
            return guideWindow.makeWindow(loadFrame: loadFrame)
        }
        // The default size as a new window opens, at a top-left corner.
        let defaultSize = newWindow().frame.size
        func atDefault(_ corner: NSPoint) -> NSRect {
            NSRect(x: corner.x, y: corner.y - defaultSize.height, width: defaultSize.width, height: defaultSize.height)
        }
        // The default width, the top-left corner 40 pt in from the visible area's.
        let corner = NSPoint(x: visible.minX + 40, y: visible.maxY - 40)
        func atCorner() {
            window.setContentSize(NSSize(width: RecoveryGuideWindow.defaultWidth, height: 500))
            window.setFrameTopLeftPoint(corner)
        }
        // Zoomed and back.
        guide.reset()
        atCorner()
        let start = window.frame
        let expected = recovery.zoomedFrame(of: window, visible: visible)
        window.zoom(nil)
        let zoomed = window.frame
        let zoomedOK = window.isZoomed && zoomed == expected
        window.zoom(nil)
        let backOK = window.frame == start && !window.isZoomed
        // Zoomed, changed as a drag or a resize by hand leaves it, then a click.
        func clickAfter(open: Bool, focused: Bool = false, change: (NSRect) -> NSRect) -> Bool {
            guide.reset()
            if open { guide.expanded = Set(0..<guide.sectionCount) }
            // The focus on the last Copy shown: in the last section, when every section is open.
            let focus = focused ? guide.copyButtons.last(where: { !$0.isHiddenOrHasHiddenAncestor }) : nil
            if let focus { window.makeFirstResponder(focus) }
            atCorner()
            window.zoom(nil)
            let changed = change(window.frame)
            window.setFrame(changed, display: false)
            guard saveZoomInFrame(window), window.isZoomed else { return false }
            window.zoom(nil)
            // Open sections stay open and laid out: the guide is taller than the window then.
            let sections = !open || (guide.expanded == Set(0..<guide.sectionCount)
                                     && guide.frame.height > (guide.superview?.bounds.height ?? .greatestFiniteMagnitude))
            let focusKept = !focused || (focus != nil && window.firstResponder === focus)
            return window.frame == atDefault(topLeft(changed)) && sections && focusKept
        }
        let dragOK = clickAfter(open: false) { $0.offsetBy(dx: 30, dy: 0) }
        let resizeOK = clickAfter(open: false) { NSRect(x: $0.minX, y: $0.minY + 6, width: $0.width, height: $0.height - 6) }
        let openDragOK = clickAfter(open: true) { $0.offsetBy(dx: 30, dy: 0) }
        // The default size is measured on the closed guide without closing a section: the focus stays where it was.
        let focusOK = clickAfter(open: true, focused: true) { $0.offsetBy(dx: 30, dy: 0) }
        window.makeFirstResponder(nil)
        guide.reset()
        // Not zoomed: 12 pt shorter than the zoomed frame and 6 pt above the bottom of the visible area, where the
        // zoomed frame moves up 6 pt, so every edge is within 10 pt of it.
        let near = NSRect(x: zoomed.minX, y: visible.minY + 6, width: zoomed.width, height: zoomed.height - 12)
        window.setFrame(near, display: false)
        let nearExpected = recovery.zoomedFrame(of: window, visible: visible)
        let nearNotZoomed = !window.isZoomed
        window.zoom(nil)
        let nearZoomed = window.isZoomed && window.frame == nearExpected
        // A second click: back to that frame, 12 pt shorter, which AppKit kept to unzoom to.
        window.zoom(nil)
        let nearOK = nearNotZoomed && nearZoomed && window.frame == near && !window.isZoomed
        // Zoomed with every section open, then closed: once the main queue has run, the frame from before the zoom.
        let closing = newWindow()
        let closingGuide = (closing.delegate as? RecoveryGuideWindow)?.guideView
        closingGuide?.expanded = Set(0..<(closingGuide?.sectionCount ?? 0))
        closing.setFrameTopLeftPoint(corner)
        let beforeClose = closing.frame
        closing.zoom(nil)
        let zoomedOpen = closing.isZoomed && closing.frame.height > beforeClose.height
        closing.performClose(nil)
        settle()
        let closeOK = zoomedOpen && closing.frame == beforeClose && !closing.isZoomed
        // After a restart: a stand-in for setFrameAutosaveName puts the saved frame back.
        func restart(saved frame: NSRect) -> (window: NSWindow, saved: Bool, zoomed: Bool) {
            var wasSaved = false, wasZoomed = false
            let restarted = newWindow {
                $0.setFrame(frame, display: false)
                wasSaved = saveZoomInFrame($0)
                wasZoomed = $0.isZoomed
            }
            return (restarted, wasSaved, wasZoomed)
        }
        func zoomsAndBack(_ window: NSWindow) -> Bool {
            let opened = window.frame
            window.zoom(nil)
            let there = window.frame == zoomed
            window.zoom(nil)
            return there && window.frame == opened
        }
        let savedZoomed = restart(saved: zoomed)
        let restartOK = savedZoomed.saved && savedZoomed.zoomed && savedZoomed.window.frame == atDefault(topLeft(zoomed))
            && zoomsAndBack(savedZoomed.window)
        let lower = restart(saved: zoomed.offsetBy(dx: 0, dy: visible.minY - zoomed.minY - 100))
        let lowerOK = lower.saved && !lower.zoomed
            && lower.window.frame == NSRect(origin: NSPoint(x: zoomed.minX, y: visible.minY), size: defaultSize)
        let shorter = restart(saved: NSRect(x: zoomed.minX, y: zoomed.minY + 30, width: zoomed.width, height: zoomed.height - 30))
        let shorterOK = shorter.saved && !shorter.zoomed && shorter.window.frame == atDefault(topLeft(zoomed))
            && zoomsAndBack(shorter.window)
        let other = NSRect(x: visible.minX + 60, y: visible.maxY - 40 - defaultSize.height - 30,
                           width: defaultSize.width + 40, height: defaultSize.height + 30)
        let otherSaved = restart(saved: other)
        let otherOK = otherSaved.saved && !otherSaved.zoomed && otherSaved.window.frame == other
        // Saved frames wider than the maximum or narrower than the minimum, taller than the zoomed frame: they open at
        // the maximum or the minimum width, the top-left corner and the height kept.
        func opensWithin(saved width: CGFloat, width expected: CGFloat) -> Bool {
            let top = NSPoint(x: visible.minX + 60, y: visible.maxY - 40)
            let height = defaultSize.height + 120
            let earlier = restart(saved: NSRect(x: top.x, y: top.y - height, width: width, height: height))
            let frame = earlier.window.frame
            return earlier.saved && !earlier.zoomed && earlier.window.contentRect(forFrameRect: frame).width == expected
                && topLeft(frame) == top && frame.height == height
        }
        let earlierOK = opensWithin(saved: 1000, width: RecoveryGuideWindow.maximumWidth)
            && opensWithin(saved: 420, width: RecoveryGuideWindow.minimumSize.width)
        // On every display (with two or more, also on those that are neither the main one nor the first): zoomed on
        // that display's visible area, then dragged 30 pt, a click gives the default size there too.
        let everyDisplayOK = NSScreen.screens.allSatisfy { display in
            let area = display.visibleFrame
            let there = newWindow()
            there.setFrameTopLeftPoint(NSPoint(x: area.minX + 40, y: area.maxY - 40))
            let expectedThere = (there.delegate as? RecoveryGuideWindow)?.zoomedFrame(of: there, visible: area)
            there.zoom(nil)
            let zoomedThere = there.frame
            let draggedThere = zoomedThere.offsetBy(dx: 30, dy: 0)
            there.setFrame(draggedThere, display: false)
            let savedThere = saveZoomInFrame(there) && there.isZoomed
            there.zoom(nil)
            return zoomedThere == expectedThere && savedThere && there.frame == atDefault(topLeft(draggedThere))
                && there.screen?.frame == display.frame
        }
        withExtendedLifetime(made) {}
        guide.reset()
        func line(_ ok: Bool, pl: String, en: String) -> String { mark(ok) + language.pick(pl: pl, en: en) }
        return [
            line(zoomedOK, pl: "powiększenie przez AppKit na tym ekranie: ramka, którą wyznacza Doppio",
                 en: "AppKit's zoom on this screen: the frame Doppio works out"),
            line(backOK, pl: "drugie kliknięcie: ramka sprzed powiększenia", en: "a second click: the frame from before"),
            line(dragOK, pl: "powiększone okno przeciągnięte: kliknięcie daje rozmiar domyślny w lewym górnym rogu okna",
                 en: "a zoomed window dragged: a click gives the default size at the window's top-left corner"),
            line(resizeOK, pl: "powiększone okno zmniejszone ręcznie o 6 pt: kliknięcie daje rozmiar domyślny",
                 en: "a zoomed window resized by hand by 6 pt: a click gives the default size"),
            line(openDragOK, pl: "to samo przeciągnięcie przy wszystkich sekcjach otwartych: rozmiar domyślny, sekcje nadal otwarte",
                 en: "the same drag with every section open: the default size, the sections still open"),
            line(focusOK, pl: "to samo przeciągnięcie z fokusem na „Kopiuj” w otwartej sekcji: fokus zostaje",
                 en: "the same drag with the focus on a Copy in an open section: the focus stays"),
            line(nearOK, pl: "okno niepowiększone 6 pt nad dołem ekranu, każda krawędź do 10 pt od ramki powiększenia: kliknięcie powiększa, drugie przywraca ramkę sprzed",
                 en: "a window not zoomed 6 pt above the bottom, every edge within 10 pt of the zoomed frame: a click zooms, a second goes back to the frame from before"),
            line(closeOK, pl: "powiększone przy wszystkich sekcjach otwartych, potem zamknięte: wraca do ramki sprzed powiększenia",
                 en: "zoomed with every section open, then closed: back to the frame from before the zoom"),
            line(restartOK, pl: "po restarcie (ramka zapisana w powiększeniu): otwiera się w rozmiarze domyślnym, powiększa się i wraca",
                 en: "after a restart (a frame saved zoomed): opens at the default size, zooms and goes back"),
            line(lowerOK, pl: "po restarcie, ta ramka zapisana 100 pt niżej, częściowo poniżej widocznego obszaru: rozmiar domyślny na jego dole",
                 en: "after a restart, that frame saved 100 pt lower, partly below the visible area: the default size at its bottom"),
            line(shorterOK, pl: "po restarcie, ramka zapisana o 30 pt niższa niż instrukcja teraz: rozmiar domyślny, powiększa się i wraca",
                 en: "after a restart, a frame saved 30 pt shorter than the guide is now: the default size, zooms and goes back"),
            line(earlierOK, pl: "po restarcie, ramka szersza niż maksimum albo węższa niż minimum: otwiera się w tych granicach",
                 en: "after a restart, a frame wider than the maximum or narrower than the minimum: opens within them"),
            line(otherOK, pl: "po restarcie, każda inna ramka: otwiera się taka, jak była zapisana",
                 en: "after a restart, any other frame: opens as it was saved"),
            line(everyDisplayOK, pl: "na każdym monitorze: powiększa się tam, a po przeciągnięciu kliknięcie daje tam rozmiar domyślny",
                 en: "on every display: zooms there, and a click after a drag gives the default size there"),
        ]
    }

    /// Every command shown (sections open) wraps only between its words (RecoveryGuide.commandBreaks): never inside a
    /// path, "$(id -u)" or a quoted predicate. A wrapped command is listed with "⏎" where its lines meet.
    private func wrapChecks(_ guide: RecoveryGuideView, size: String) -> [String] {
        let commands = guide.subviewsDeep(GuideText.self)
            .filter { ($0.style == .command || $0.style == .heroCommand) && !$0.isHiddenOrHasHiddenAncestor }
        var lines = ["", language.pick(pl: "Polecenia łamią się tylko między słowami (\(size), wszystkie sekcje otwarte)",
                                       en: "Commands wrap only between their words (\(size), every section open)")]
        var wrapped: [String] = []
        var bad = 0
        for text in commands {
            let starts = text.lineStarts
            let allowed = RecoveryGuide.commandBreaks(text.string)
            let ok = starts.first == 0 && starts.dropFirst().allSatisfy(allowed.contains)
            if !ok { bad += 1 }
            guard starts.count > 1 else { continue }
            let string = text.string as NSString
            let pieces = zip(starts, starts.dropFirst().map { $0 } + [string.length]).map {
                string.substring(with: NSRange(location: $0, length: $1 - $0))
            }
            wrapped.append((ok ? "  " : "  BAD ") + pieces.joined(separator: "⏎ "))
        }
        lines.append(mark(bad == 0 && !commands.isEmpty)
                     + language.pick(pl: "\(commands.count) poleceń, złamane: \(wrapped.count)",
                                     en: "\(commands.count) commands, wrapped: \(wrapped.count)"))
        return lines + wrapped
    }

    /// The guide's controls as a reader uses them, each result checked.
    private func guideChecks(window: NSWindow, guide: RecoveryGuideView, pasteboard: NSPasteboard) -> [String] {
        var lines = [language.pick(pl: "Każdy przycisk „Kopiuj”: co kładzie do schowka (prywatnego, nie systemowego), jak się nazywa potem i co mówi VoiceOver.",
                                   en: "Every Copy button: what it puts on the pasteboard (a private one, not the Mac's), its title after, what VoiceOver says."),
                     ""]
        var announced: [String] = []
        guide.onAnnounce = { announced.append($0) }
        guide.reset()
        guide.expanded = Set(0..<guide.sectionCount)
        for button in guide.copyButtons {
            pasteboard.clearContents()
            button.performClick(nil)
            let copied = pasteboard.string(forType: .string)
            let types = (pasteboard.types ?? []).map(\.rawValue).joined(separator: ", ")
            lines.append(mark(copied == button.command) + (copied.map { "[\($0)]" } ?? "nothing")
                         + "  (\(types)); „\(button.title)”; VoiceOver: „\(announced.last ?? "-")”")
        }
        guide.onAnnounce = nil
        lines += wrapChecks(guide, size: language.pick(pl: "okno jak się otwiera", en: "the window as it opens"))
        // The rows: VoiceOver's press, Space, → and ←.
        guide.reset()
        let rows = guide.subviewsDeep(DisclosureRow.self)
        lines += ["", language.pick(pl: "Wiersze sekcji: naciśnięcie VoiceOver, Spacja, → i ←", en: "Section rows: VoiceOver press, Space, → and ←"), ""]
        func key(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = []) -> NSEvent? {
            Self.key(code, characters, flags, in: window)
        }
        for (index, row) in rows.enumerated() {
            var states: [Bool] = []
            _ = row.accessibilityPerformPress()
            states.append(guide.expanded.contains(index))
            _ = row.accessibilityPerformPress()
            states.append(guide.expanded.contains(index))
            if let space = key(49, " ") { row.keyDown(with: space) }
            states.append(guide.expanded.contains(index))
            if let left = key(123, "\u{F702}") { row.keyDown(with: left) }
            states.append(guide.expanded.contains(index))
            if let right = key(124, "\u{F703}") { row.keyDown(with: right) }
            states.append(guide.expanded.contains(index))
            let value = (row.accessibilityValue() as? NSNumber)?.intValue ?? -1
            lines.append(mark(states == [true, false, true, false, true] && value == 1)
                         + "\(row.title): \(states.map { $0 ? "open" : "closed" }.joined(separator: " → ")), AXValue \(value)")
        }
        // Tab: every button and row, top to bottom, each in view as it gets the focus (with Keyboard Navigation off on
        // this Mac too); the sections closed, then all open.
        lines += ["", language.pick(pl: "Tab (Nawigacja klawiaturą: \(NSApp.isFullKeyboardAccessEnabled ? "wł." : "wył."))",
                                    en: "Tab (Keyboard Navigation: \(NSApp.isFullKeyboardAccessEnabled ? "on" : "off"))")]
        lines += tabChecks(window: window, guide: guide)
        // Shift-Tab from the focus as the window opens goes to the last row.
        guide.reset()
        window.makeFirstResponder(window.initialFirstResponder)
        Self.tab(window, back: true)
        let last = (window.firstResponder as? DisclosureRow)?.title
        lines += ["", language.pick(pl: "Shift-Tab od fokusu przy otwarciu: ostatni wiersz", en: "Shift-Tab from the focus as it opens: the last row"),
                  mark(last == guide.subviewsDeep(DisclosureRow.self).last?.title) + (last ?? "-")]
        // In a text Tab is the text's own: AppKit goes on to the button after it, Shift-Tab back to the one before. From
        // step 1: Open Terminal beside it; back: the first aid's Copy.
        guide.reset()
        let stepOne = guide.subviewsDeep(StepList.self).first?.subviewsDeep(GuideText.self).first
        let terminal = guide.subviewsDeep(GuideButton.self).first { !($0 is CopyButton) }
        var afterStep: NSResponder?
        var beforeStep: NSResponder?
        if let stepOne {
            window.makeFirstResponder(stepOne)
            Self.tab(window)
            afterStep = window.firstResponder
            window.makeFirstResponder(stepOne)
            Self.tab(window, back: true)
            beforeStep = window.firstResponder
        }
        lines += ["", language.pick(pl: "Tab z tekstu kroku 1: „Otwórz Terminal” obok niego; Shift-Tab: „Kopiuj” pierwszej pomocy",
                                    en: "Tab from step 1’s text: Open Terminal beside it; Shift-Tab: the first aid’s Copy"),
                  mark(terminal != nil && afterStep === terminal && beforeStep != nil && beforeStep === guide.firstAidButton)
                      + "\(stopName(afterStep)) / \(stopName(beforeStep))"]
        // As it opens: the guide itself has the focus (no ring anywhere); Tab goes to the first Copy.
        guide.reset()
        window.makeFirstResponder(window.initialFirstResponder)
        let opening = window.initialFirstResponder === guide && window.firstResponder === guide
        Self.tab(window)
        let fromOpening = window.firstResponder as? CopyButton
        lines += ["", language.pick(pl: "Przy otwarciu: fokus na samej instrukcji (bez pierścienia), Tab → pierwszy „Kopiuj”",
                                    en: "As it opens: the focus on the guide itself (no ring), Tab → the first Copy"),
                  mark(opening && fromOpening != nil && fromOpening === guide.firstAidButton) + (fromOpening?.command ?? "-")]
        // A section opened as a click opens it, after Tab has been used: Tab from its row goes into the section, to its
        // first Copy (the order follows the open section).
        if let group = guide.subviewsDeep(SectionGroup.self).first, group.entries.count > 2 {
            let entry = group.entries[2]
            _ = entry.row.accessibilityPerformPress()
            window.makeFirstResponder(entry.row)
            Self.tab(window)
            let inside = window.firstResponder as? CopyButton
            let first = entry.content.subviewsDeep(CopyButton.self).first
            lines += ["", language.pick(pl: "Tab z wiersza otwartej sekcji: jej pierwszy „Kopiuj”", en: "Tab from an open section’s row: its first Copy"),
                      mark(inside != nil && inside === first) + (inside?.command ?? "-")]
        }
        // Return copies the recovery command from a text too (a click gives a text the focus), and the focus stays.
        guide.reset()
        pasteboard.clearContents()
        var returnStays = false
        if let subtitle = guide.subviewsDeep(GuideText.self).dropFirst().first, let event = key(36, "\r") {
            window.makeFirstResponder(subtitle)
            window.sendEvent(event)
            returnStays = window.firstResponder === subtitle
        }
        let returned = pasteboard.string(forType: .string)
        lines += ["", language.pick(pl: "Return w tekście: polecenie awaryjne, fokus zostaje", en: "Return in a text: the recovery command, the focus stays"),
                  mark(returned == MenuText.recoveryCommand && returnStays) + (returned ?? "-")]
        lines += ["", language.pick(pl: "Duże pole i Return: polecenie awaryjne", en: "The large box and Return: the recovery command"),
                  mark(guide.firstAidButton?.command == MenuText.recoveryCommand) + (guide.firstAidButton?.command ?? "-")]
        // Space presses the Copy with the focus (one in the last section, scrolled to; never Open Terminal) and does not
        // scroll; ⇧Space still scrolls back.
        guide.reset()
        guide.expanded = Set(0..<guide.sectionCount)
        pasteboard.clearContents()
        var spaceResult = "-"
        var spaceOK = false
        if let group = guide.subviewsDeep(SectionGroup.self).first, let button = group.entries.last?.content.subviewsDeep(CopyButton.self).first,
           let clip = guide.enclosingScrollView?.contentView {
            window.makeFirstResponder(button)
            let before = Int(clip.bounds.minY)
            if window.firstResponder === button, let space = key(49, " ") { window.sendEvent(space) }
            let copied = pasteboard.string(forType: .string)
            let after = Int(clip.bounds.minY)
            if let back = key(49, " ", .shift) { window.sendEvent(back) }
            let back = Int(clip.bounds.minY)
            spaceOK = before > 0 && copied == button.command && after == before && back < after
            spaceResult = "[\(copied ?? "nothing")], \(before) → \(after) → \(back) pt"
        }
        lines += ["", language.pick(pl: "Spacja na „Kopiuj” z fokusem: to polecenie, bez przewijania; ⇧Spacja przewija wstecz",
                                    en: "Space on the focused Copy: its command, no scrolling; ⇧Space scrolls back"),
                  mark(spaceOK) + spaceResult]
        // A block's selection stays when Tab moves the focus on, and ⌘C (the window's delegate) copies it.
        guide.reset()
        pasteboard.clearContents()
        var selectionResult = "-"
        var selectionOK = false
        if let subtitle = guide.subviewsDeep(GuideText.self).dropFirst().first, (subtitle.string as NSString).length > 10 {
            let range = NSRange(location: 3, length: 7)
            window.makeFirstResponder(subtitle)
            subtitle.setSelectedRange(range)
            Self.tab(window)
            let focus = window.firstResponder
            let copied = (focus ?? window).tryToPerform(#selector(NSText.copy(_:)), with: nil)
            let expected = (subtitle.string as NSString).substring(with: range)
            let result = pasteboard.string(forType: .string)
            selectionOK = focus is GuideButton && copied && result == expected
            selectionResult = "\(stopName(focus)): [\(result ?? "nothing")]"
        }
        lines += ["", language.pick(pl: "Zaznaczenie w bloku, Tab na przycisk, ⌘C: to zaznaczenie", en: "A block’s selection, Tab to a button, ⌘C: that selection"),
                  mark(selectionOK) + selectionResult]
        // A click in a text after ⌘A (a caret left) ends the whole guide's selection, as anywhere in macOS.
        guide.reset()
        guide.selectAllText()
        if let stepOne {
            window.makeFirstResponder(stepOne)
            stepOne.setSelectedRange(NSRange(location: 2, length: 0))
        }
        let stillSelected = guide.subviewsDeep(GuideText.self).filter { $0.selectedRange().length > 0 }.count
        lines += ["", language.pick(pl: "⌘A, potem klik w tekście: nic nie zostaje zaznaczone", en: "⌘A, then a click in a text: nothing stays selected"),
                  mark(!guide.hasSelection && stillSelected == 0) + language.pick(pl: "zaznaczone bloki: \(stillSelected)", en: "blocks selected: \(stillSelected)")]
        window.makeFirstResponder(nil)
        // ⌘A and ⌘C with no text focused (the window's delegate), then from a text.
        guide.reset()
        pasteboard.clearContents()
        let selected = window.tryToPerform(#selector(NSText.selectAll(_:)), with: nil)
        let copied = window.tryToPerform(#selector(NSText.copy(_:)), with: nil)
        let all = pasteboard.string(forType: .string) ?? ""
        let commandsShown = guide.copyButtons.filter { !$0.isHiddenOrHasHiddenAncestor }.map(\.command)
        lines += ["", language.pick(pl: "⌘A, potem ⌘C (sekcje zwinięte): cały widoczny tekst", en: "⌘A, then ⌘C (sections closed): all the text shown"),
                  mark(selected && copied && commandsShown.allSatisfy { all.contains($0) }), ""]
        lines += all.components(separatedBy: "\n").map { "  " + $0 }
        guide.reset()
        pasteboard.clearContents()
        if let text = guide.subviewsDeep(GuideText.self).first(where: { !$0.isHiddenOrHasHiddenAncestor }) {
            text.selectAll(nil)
            text.copy(nil)
        }
        lines += ["", language.pick(pl: "⌘A i ⌘C w tekście dają to samo", en: "⌘A and ⌘C in a text give the same"),
                  mark(pasteboard.string(forType: .string) == all)]
        // The same from the focus the window opens with (the guide itself), up its responder chain to the window's
        // delegate.
        guide.reset()
        pasteboard.clearContents()
        window.makeFirstResponder(window.initialFirstResponder)
        let chain = window.firstResponder ?? window
        let chainSelected = chain.tryToPerform(#selector(NSText.selectAll(_:)), with: nil)
        let chainCopied = chain.tryToPerform(#selector(NSText.copy(_:)), with: nil)
        lines += ["", language.pick(pl: "⌘A i ⌘C od fokusu przy otwarciu dają to samo",
                                    en: "⌘A and ⌘C from the focus as it opens give the same"),
                  mark(chain === guide && chainSelected && chainCopied && pasteboard.string(forType: .string) == all)]
        // The keys scroll the guide (every section open) from the focus it opens with.
        guide.reset()
        guide.expanded = Set(0..<guide.sectionCount)
        window.makeFirstResponder(window.initialFirstResponder)
        var positions: [Int] = []
        // Only from the guide itself: Space on a focused button would press it (Open Terminal opens Terminal).
        if let clip = guide.enclosingScrollView?.contentView, window.firstResponder === guide {
            let presses: [(UInt16, String, NSEvent.ModifierFlags)] = [
                (121, "\u{F72D}", []), (125, "\u{F701}", []), (119, "\u{F72B}", []), (126, "\u{F700}", []),
                (115, "\u{F729}", []), (49, " ", []), (49, " ", .shift), (125, "\u{F701}", .command), (126, "\u{F700}", .command),
            ]
            positions.append(Int(clip.bounds.minY))
            for (code, characters, flags) in presses {
                if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                                windowNumber: window.windowNumber, context: nil, characters: characters,
                                                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code) {
                    window.firstResponder?.keyDown(with: event)
                }
                positions.append(Int(clip.bounds.minY))
            }
        }
        let end = positions.max() ?? 0
        let scrolled = positions.count == 10 && positions[0] == 0 && positions[1] > 0 && positions[2] > positions[1]
            && positions[3] == end && positions[4] < end && positions[5] == 0 && positions[6] > 0 && positions[7] == 0
            && positions[8] == end && positions[9] == 0
        lines += ["", language.pick(pl: "Klawisze przewijają instrukcję od fokusu przy otwarciu (Page Down, ↓, End, ↑, Home, Spacja, ⇧Spacja, ⌘↓, ⌘↑)",
                                    en: "The keys scroll the guide from the focus as it opens (Page Down, ↓, End, ↑, Home, Space, ⇧Space, ⌘↓, ⌘↑)"),
                  mark(scrolled) + positions.map(String.init).joined(separator: " → ") + " pt"]
        guide.reset()
        window.makeFirstResponder(nil)
        return lines
    }

    /// Every accessibility element in `window`, indented by depth: role (and subrole), label, title, value, value
    /// description, help, and "off" when disabled.
    private func accessibilityLines(_ window: NSWindow?) -> [String] {
        var lines: [String] = []
        func visit(_ object: Any, depth: Int) {
            guard let element = object as? NSAccessibilityProtocol else {
                lines.append(String(repeating: "  ", count: depth) + "\(type(of: object))")
                return
            }
            var next = depth
            if element.isAccessibilityElement() {
                let role = element.accessibilityRole()
                var parts = [(role?.rawValue ?? "?") + (element.accessibilitySubrole().map { " (\($0.rawValue))" } ?? "")]
                if let label = element.accessibilityLabel(), !label.isEmpty { parts.append("label " + language.quoted(label)) }
                if let title = element.accessibilityTitle(), !title.isEmpty { parts.append("title " + language.quoted(title)) }
                if let value = element.accessibilityValue() { parts.append("value " + language.quoted("\(value)")) }
                if let description = element.accessibilityValueDescription(), !description.isEmpty {
                    parts.append("description " + language.quoted(description))
                }
                if let help = element.accessibilityHelp(), !help.isEmpty { parts.append("help " + language.quoted(help)) }
                if role != .window, !element.isAccessibilityEnabled() { parts.append("off") }
                lines.append(String(repeating: "  ", count: depth) + parts.joined(separator: ", "))
                next += 1
            }
            for child in element.accessibilityChildren() ?? [] { visit(child, depth: next) }
        }
        if let window { visit(window, depth: 0) }
        return lines
    }

    // MARK: Rendering

    /// The header as the menu holds it, on the window background, after its height has settled.
    private func renderHeader(_ header: HeaderHostingView, appearance: NSAppearance.Name, to name: String) {
        let background = Background(frame: header.frame)
        let window = offscreenWindow(appearance)
        window.contentView = background
        background.addSubview(header)
        header.setFrameOrigin(.zero)
        settle()
        background.frame = NSRect(origin: .zero, size: header.frame.size)
        window.setContentSize(header.frame.size)
        settle()
        write(background, to: name)
        header.removeFromSuperview()
    }

    private func render(_ view: NSView, appearance: NSAppearance.Name, to name: String) {
        let window = offscreenWindow(appearance)
        window.contentView = view
        view.frame = NSRect(origin: .zero, size: view.fittingSize)
        settle()
        view.frame = NSRect(origin: .zero, size: view.fittingSize)
        write(view, to: name)
    }

    /// A window's frame view (title bar included), in the given appearance.
    private func renderFrame(of view: NSView?, appearance: NSAppearance.Name, to name: String) {
        guard let view, let window = view.window else { return }
        window.appearance = NSAppearance(named: appearance)
        window.layoutIfNeeded()
        settle()
        write(view, to: name)
    }

    private func offscreenWindow(_ appearance: NSAppearance.Name) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.isReleasedWhenClosed = false
        return window
    }

    private func settle() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
    }

    private func write(_ view: NSView, to name: String) {
        view.layoutSubtreeIfNeeded()
        guard view.bounds.width > 0, view.bounds.height > 0,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent(name + ".png"))
    }
}

// MARK: - Snapshot states

private func battery(_ percent: Int, tte: Int? = 300) -> PowerSnapshot {
    PowerSnapshot(onBattery: true, batteryPercent: percent, timeToEmptyMinutes: tte)
}

private func normal(_ power: PowerSnapshot = battery(82), notice: HelperState.Notice? = nil, foreign: Bool = false,
                    control: Bool = true, blocker: HelperState.EnableBlocker? = nil) -> HelperState {
    HelperState(mode: .normal, deadline: nil, baseVersion: 3, notice: notice, foreignFlag: foreign,
                flagControlOK: control, enableBlocker: blocker, power: power)
}

private func noSleep(until deadline: Date? = nil, _ power: PowerSnapshot = battery(82)) -> HelperState {
    HelperState(mode: .noSleep, deadline: deadline, baseVersion: 4, notice: nil, foreignFlag: false,
                flagControlOK: true, enableBlocker: nil, power: power)
}

/// The window background behind a rendered header (the menu's own material cannot be captured offscreen).
private final class Background: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
    }
}

/// Every icon of the family: the status item in each state, the mode commands' images beside the menu's
/// other symbols, and the header glyphs.
private struct IconSheet: View {
    private struct Bar: Identifiable {
        let id: String
        let mode: IconState.Mode
        let badge: IconState.Badge
        var dimmed = false
    }

    let language: Language

    private var bars: [Bar] {
        [
            Bar(id: language.pick(pl: "normalny", en: "off"), mode: .normal, badge: .none),
            Bar(id: language.pick(pl: "bez uśpienia", en: "Stay Awake"), mode: .awake, badge: .none),
            Bar(id: language.pick(pl: "komunikat", en: "notice"), mode: .normal, badge: .notice),
            Bar(id: "problem", mode: .normal, badge: .alert),
            Bar(id: language.pick(pl: "problem, bez uśpienia", en: "problem, Stay Awake"), mode: .awake, badge: .alert),
            Bar(id: language.pick(pl: "łączenie", en: "connecting"), mode: .normal, badge: .none, dimmed: true),
        ]
    }
    private let symbols = ["timer", "moon.zzz", "doc.on.doc", "eye.slash", "lifepreserver"]
    private var glyphs: [(String, Header.Glyph)] {
        [
            (language.pick(pl: "normalny", en: "off"), .normal), (language.pick(pl: "bez uśpienia", en: "Stay Awake"), .awake),
            (language.pick(pl: "nieznany", en: "unknown"), .unknown), (language.pick(pl: "łączenie", en: "connecting"), .connecting),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            caption(language.pick(pl: "Pasek menu, 22 pt (łączenie: przygaszone przez appearsDisabled)",
                                  en: "Menu bar, 22 pt (connecting: dimmed by appearsDisabled)"))
            HStack(alignment: .top, spacing: 16) {
                ForEach(bars) { bar in
                    VStack(spacing: 4) {
                        Image(nsImage: StatusIcon.image(mode: bar.mode, badge: bar.badge))
                            .renderingMode(.template)
                            .foregroundStyle(Color(nsColor: .labelColor))
                            .opacity(bar.dimmed ? 0.35 : 1)
                            .frame(width: 22, height: 22)
                        caption(bar.id)
                    }
                }
            }
            caption(language.pick(pl: "Pozycje menu, 16 pt: Włącz, Wyłącz i symbole obok",
                                  en: "Menu items, 16 pt: Turn On, Turn Off and the symbols beside them"))
            HStack(spacing: 14) {
                ForEach([true, false], id: \.self) { steaming in
                    Image(nsImage: StatusIcon.menuImage(steaming: steaming)).renderingMode(.template)
                        .foregroundStyle(Color(nsColor: .labelColor))
                }
                ForEach(symbols, id: \.self) { name in
                    Image(systemName: name).font(.system(size: 13)).imageScale(.small)
                        .foregroundStyle(Color(nsColor: .labelColor))
                }
            }
            caption(language.pick(pl: "Nagłówek, koło 26 pt", en: "Header, 26 pt circle"))
            HStack(alignment: .top, spacing: 16) {
                ForEach(glyphs, id: \.0) { glyph in
                    VStack(spacing: 4) {
                        StatusHeaderGlyph(glyph: glyph.1)
                        caption(glyph.0)
                    }
                }
            }
        }
        .padding(16)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 10)).foregroundStyle(Color(nsColor: .secondaryLabelColor))
    }
}

private extension IconState {
    func dumpText(_ language: Language) -> String {
        let shape = mode == .awake ? language.pick(pl: "filiżanka z kawą i parą", en: "cup with coffee and steam")
            : language.pick(pl: "pusta filiżanka", en: "empty cup")
        let mark = switch badge {
        case .none: ""
        case .notice: language.pick(pl: " + kropka", en: " + dot")
        case .alert: " + " + language.quoted("!")
        }
        return shape + mark + (connecting ? language.pick(pl: ", przygaszona", en: ", dimmed") : "")
    }
}
