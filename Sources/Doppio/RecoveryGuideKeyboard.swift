// RecoveryGuideKeyboard.swift: the page's focus and scroll keys; GuideButton and GuideFocus, what Tab and clicks focus.
import AppKit

extension RecoveryGuideView {
    /// The window's first responder as it opens: nothing shows a focus ring (AppKit would otherwise focus the first
    /// button, which here is always a key view), and Tab goes on to the first Copy. Not a stop of its own for Tab.
    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { false }

    /// Page Up and Page Down, Home and End, ↑ and ↓ (with ⌘: to an end) scroll the guide; Space (⇧Space back) too, as
    /// in Safari and Preview. From the focus the window opens with, and the scroll keys and ⇧Space also from a focused
    /// button or row (where Space presses the button or toggles the row). Every other key goes on up the chain (Tab,
    /// Return, Esc).
    override func keyDown(with event: NSEvent) {
        guard let scroll = enclosingScrollView else { return super.keyDown(with: event) }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let y = scroll.contentView.bounds.minY
        let line: CGFloat = 40
        let page = max(line, scroll.contentView.bounds.height - line)
        switch event.keyCode {
        case 121: scrollTo(y: y + page)                                      // Page Down
        case 116: scrollTo(y: y - page)                                      // Page Up
        case 119: scrollToEnd()                                              // End
        case 115: scrollTo(y: 0)                                             // Home
        case 125: flags.contains(.command) ? scrollToEnd() : scrollTo(y: y + line)  // ↓, ⌘↓
        case 126: flags.contains(.command) ? scrollTo(y: 0) : scrollTo(y: y - line) // ↑, ⌘↑
        case 49: scrollTo(y: flags.contains(.shift) ? y - page : y + page)   // Space, ⇧Space
        default: super.keyDown(with: event)
        }
    }
}

/// A button the Tab key reaches even with Keyboard Navigation off: in this window the buttons are all there is to
/// reach. A click focuses it only with Keyboard Navigation on, as any button.
class GuideButton: NSButton {
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }
    override var acceptsFirstResponder: Bool { isEnabled && GuideFocus.accepts }

    /// Space presses the button with the focus. AppKit presses it only once the key reaches the window, and the guide
    /// view on the way there takes Space to scroll. ⇧Space still scrolls back.
    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.shift, .control, .option, .command])
        guard event.keyCode == 49, modifiers.isEmpty else { return super.keyDown(with: event) }
        if !event.isARepeat, canBecomeKeyView { performClick(nil) }
    }

    /// The focus in view: AppKit scrolls only to a text it focuses, not to a button. A copy button with its command.
    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        GuideFocus.reveal(self is CopyButton ? superview ?? self : self)
        return true
    }
}

/// Focus by the keyboard always; by a click only with Keyboard Navigation on (the system's rule for buttons).
enum GuideFocus {
    @MainActor static var accepts: Bool {
        NSApp.isFullKeyboardAccessEnabled || NSApp.currentEvent?.type != .leftMouseDown
    }

    /// Scrolls the guide the least that shows `view` whole, with 8 pt above and below it. Not for a click: with
    /// Keyboard Navigation on AppKit gives the focus before mouseDown, and a scroll then would move the button or row
    /// from under the pointer.
    @MainActor static func reveal(_ view: NSView) {
        guard NSApp.currentEvent?.type != .leftMouseDown else { return }
        _ = view.scrollToVisible(view.bounds.insetBy(dx: 0, dy: -8))
    }
}
