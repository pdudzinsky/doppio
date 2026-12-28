import AppKit
import CoreText
import DoppioMenu

/// The time window's dial: a 24-hour clock face (DialFace) drawn as an open ring on the window's background, in
/// the system's colours. Noon is at the top (the sun symbol), midnight at the bottom (the moon), mornings on the
/// left and evenings on the right, so one turn is the whole range of a limit (1 min to 24 h) and every end time has
/// exactly one place. The arc from now to the end runs in the accent colour along a track of system fill; it
/// crosses the moon exactly when the end moves to tomorrow. In a 12-hour region the face shows 12-hour numerals
/// with AM on the left half and PM on the right.
///
/// The value is a clock time (ClockTime). Dragging the handle snaps to 5 minutes (1 minute with Option) and may go
/// round freely; a click on the ring moves the handle there. The scroll wheel, the arrow keys (5 minutes, Shift
/// 1 hour, Option 1 minute), Page Up/Down (1 hour), Home/End (the earliest and the latest end) and VoiceOver step
/// within the range and stop at its ends (MenuText.windowStep); typed digits ("1850", "730p") set a time
/// (TypedTime). Return commits and Esc cancels. VoiceOver sees one adjustable slider. The pad round the ring
/// belongs to the window: a press there moves it.
@MainActor
final class LimitDial: NSView {
    /// After every change the owner made (not after `set`).
    var onChange: ((ClockTime) -> Void)?
    /// Return or Enter.
    var onReturn: (() -> Void)?
    /// Esc.
    var onEscape: (() -> Void)?

    /// The moment the arc starts from; the panel sets it every second.
    var now = Date() {
        didSet { needsDisplay = true }
    }
    /// "Change Time Limit": the current end, marked on the ring.
    var currentEnd: Date? {
        didSet { needsDisplay = true }
    }
    private(set) var value = ClockTime(hour: 12, minute: 0)

    private let text: MenuText
    /// The face's clock: the AM and PM of a 12-hour one (nil on a 24-hour one) and the numerals. Read again at every
    /// opening (`set`), so the face follows a change of the 24-hour setting as the end time in the middle does.
    private var periods: (am: String, pm: String)?
    private var numerals: [DialNumeral] = []

    // MARK: Geometry (points; the view is flipped, angles grow clockwise)

    static let pad: CGFloat = 10
    /// The dial's own circle: the ring and the now pointer. Outside it the pad works like the window's background.
    static let radius: CGFloat = 140
    static var side: CGFloat { 2 * (radius + pad) }
    /// The track: the middle of the ring and its width.
    private static let track = (radius: CGFloat(122), width: CGFloat(22))
    /// From the view's edge to the outside of the ring: the panel spaces the ring, not the view.
    static var ringInset: CGFloat { pad + radius - track.radius - track.width / 2 }
    private var trackRadius: CGFloat { Self.track.radius }
    private var trackWidth: CGFloat { Self.track.width }
    private let handleRadius: CGFloat = 9
    private let tickOuter: CGFloat = 103
    private let numeralRadius: CGFloat = 86
    /// A press this close to the handle's centre takes it.
    private let grabRadius: CGFloat = 18

    private var center: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }
    private var calendar: Calendar { text.calendar }

    // MARK: Interaction state

    private var dragging = false
    /// Minutes between the pointer and the handle's time when the handle was taken, so taking it moves nothing.
    private var grabOffset: Double = 0
    private var typed: TypedTime?
    private var typingEnd: Timer?
    private var scrollCarry: CGFloat = 0
    /// One beep at a range end per trackpad gesture, or per run of wheel notches.
    private var scrollBeeped = false
    /// When the last wheel notch came: a pause of 0.3 s starts a new run.
    private var lastNotch: TimeInterval = 0
    /// One beep per key press, however long a held key repeats against a range end.
    private var pressBeeped = false
    /// The arc as drawn while it animates: minutes from now to the end.
    private var shownSweep: Double?
    private var animation: (from: Double, to: Double, start: CFTimeInterval, duration: CFTimeInterval)?
    private var link: CADisplayLink?
    /// The arc and the lit sun or moon are in the accent colour: a new one (System Settings ▸ Appearance) redraws.
    nonisolated(unsafe) private var colorsObserver: NSObjectProtocol?
    /// The arc and the lit sun or moon are grey while the window looks inactive (looksActive): the dial redraws
    /// whenever its window or that window's sheet becomes or stops being the key window.
    nonisolated(unsafe) private var keyObservers: [NSObjectProtocol] = []

    init(text: MenuText) {
        self.text = text
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        readClock()
        toolTip = text.dialHelp
        colorsObserver = NotificationCenter.default.addObserver(forName: NSColor.systemColorsDidChangeNotification,
                                                                object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.needsDisplay = true }
        }
        keyObservers = [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window, let changed = note.object as? NSWindow,
                          changed === window || changed.sheetParent === window else { return }
                    self.needsDisplay = true
                }
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit {
        if let colorsObserver { NotificationCenter.default.removeObserver(colorsObserver) }
        for observer in keyObservers { NotificationCenter.default.removeObserver(observer) }
    }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: Self.side, height: Self.side) }
    override var mouseDownCanMoveWindow: Bool { false }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    // MARK: Value

    /// A value from the model (an opening): no animation, no onChange. The face reads the clock setting again.
    func set(_ value: ClockTime) {
        endTyping()
        stopAnimation()
        readClock()
        self.value = value
        changed(notify: false)
    }

    /// A 12- or 24-hour face, as the end time in the middle is written now (MenuText.dialPeriods). Read at an
    /// opening, not at every draw: each read builds a DateFormatter.
    private func readClock() {
        periods = text.dialPeriods
        numerals = text.dialNumerals
    }

    /// The opening: the arc fills from now to the end (not with Reduce Motion).
    func pour() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        animate(from: 0, to: sweep(for: value), duration: 0.7)
    }

    /// For `--snapshot`: digits and letters as if typed, to show the typing state.
    func simulateTyping(_ keys: String) {
        for key in keys { _ = type(key) }
        typingEnd?.invalidate()
        typingEnd = nil
    }

    /// The end: today at the value, or tomorrow.
    private var target: Date { MenuText.windowTarget(value, now: now, calendar: calendar) }

    private func sweep(for value: ClockTime) -> Double { DialFace.sweep(to: value, now: now, calendar: calendar) }

    /// A change the owner made. It slides (0.18 s) when asked to, unless the arc would move by half a turn or more
    /// (a drag or an AM/PM switch across now) or Reduce Motion is on.
    private func userSet(_ newValue: ClockTime, animated: Bool) {
        guard newValue != value else { return }
        let from = shownSweep ?? sweep(for: value)
        value = newValue
        let to = sweep(for: newValue)
        if animated, abs(to - from) < 720, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            animate(from: from, to: to, duration: 0.18)
        } else {
            stopAnimation()
        }
        changed(notify: true)
    }

    private func changed(notify: Bool) {
        needsDisplay = true
        noteFocusRingMaskChanged()
        window?.invalidateCursorRects(for: self)
        if notify {
            onChange?(value)
            NSAccessibility.post(element: self, notification: .valueChanged)
        }
    }

    /// The keys, the scroll wheel and VoiceOver: `minutes` on (MenuText.windowStep), stopping at the range's ends.
    /// False when the value is already at the end.
    private func step(_ minutes: Int) -> Bool {
        endTyping()
        guard let next = MenuText.windowStep(value, by: minutes, now: now, calendar: calendar) else { return false }
        userSet(next, animated: true)
        return true
    }

    /// Home and End: the earliest or the latest end. False when the value is already there.
    private func jump(to end: ClockTime) -> Bool {
        endTyping()
        guard end != value else { return false }
        userSet(end, animated: true)
        return true
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        // The semantic colours (and their cgColor) resolve against the appearance the dial is drawn in.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let look = LimitLook(effectiveAppearance)
            let active = looksActive
            drawTrack(ctx, look)
            drawTicks(ctx, look, active: active)
            drawArc(ctx, active: active)
            drawNow(ctx, look)
            drawCurrentEnd(ctx, look)
            drawHandle(ctx, look)
            drawReadout(look)
        }
    }

    /// The window looks active, as the system draws its controls: it is the key window, or its sheet (an alert)
    /// is. Only then are the arc and a lit sun or moon in the accent colour; in an inactive window they turn grey
    /// with the window's own buttons. `--snapshot` draws the active look (LimitPanel.snapshotActive).
    private var looksActive: Bool {
        guard let window else { return false }
        return LimitPanel.snapshotActive || window.isKeyWindow || window.attachedSheet?.isKeyWindow == true
    }

    private func angle(_ minuteOfDay: Double) -> CGFloat { CGFloat(DialFace.angle(minuteOfDay: minuteOfDay)) }

    private func point(_ angle: CGFloat, _ radius: CGFloat) -> CGPoint {
        CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }

    private var nowMinute: Double { DialFace.minuteOfDay(of: now, calendar: calendar) }
    private var shownLength: Double { shownSweep ?? sweep(for: value) }
    private var startAngle: CGFloat { angle(nowMinute) }
    private var endAngle: CGFloat { startAngle + CGFloat(shownLength / 1440) * 2 * .pi }
    private var handleCenter: CGPoint { point(endAngle, trackRadius) }
    /// Where the handle comes to rest: at the value, not where it is drawn while the arc slides or fills there.
    private var restingHandleCenter: CGPoint {
        point(startAngle + CGFloat(sweep(for: value) / 1440) * 2 * .pi, trackRadius)
    }
    private var shownHandleRadius: CGFloat { handleRadius * (dragging ? 1.12 : 1) }

    private func circle(_ c: CGPoint, _ r: CGFloat) -> CGRect {
        CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
    }

    /// The ring the arc runs in: a system fill straight on the window's background. With Increase Contrast a
    /// stronger fill, edged on both sides.
    private func drawTrack(_ ctx: CGContext, _ look: LimitLook) {
        ctx.saveGState()
        ctx.setStrokeColor((look.highContrast ? NSColor.systemFill : .secondarySystemFill).cgColor)
        ctx.setLineWidth(trackWidth)
        ctx.strokeEllipse(in: circle(center, trackRadius))
        if look.highContrast {
            ctx.setStrokeColor(NSColor.tertiaryLabelColor.cgColor)
            ctx.setLineWidth(1)
            ctx.strokeEllipse(in: circle(center, trackRadius + trackWidth / 2 - 0.5))
            ctx.strokeEllipse(in: circle(center, trackRadius - trackWidth / 2 + 0.5))
        }
        ctx.restoreGState()
    }

    /// Hour ticks, the numerals every three hours, the sun at noon and the moon at midnight, inside the ring in the
    /// label greys.
    private func drawTicks(_ ctx: CGContext, _ look: LimitLook, active: Bool) {
        ctx.saveGState()
        ctx.setLineCap(.round)
        for hour in 0..<24 {
            let major = hour % 3 == 0
            let a = angle(Double(hour * 60))
            let color: NSColor = major ? (look.highContrast ? .labelColor : .secondaryLabelColor)
                : (look.highContrast ? .secondaryLabelColor : .tertiaryLabelColor)
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(major ? (look.highContrast ? 2 : 1.5) : (look.highContrast ? 1.4 : 1))
            ctx.move(to: point(a, tickOuter - (major ? 6 : 3.5)))
            ctx.addLine(to: point(a, tickOuter))
            ctx.strokePath()
        }
        ctx.restoreGState()

        let numeralFont = Self.rounded(11.5, .medium)
        let periodFont = Self.rounded(8, .bold)
        for numeral in numerals {
            let label = NSAttributedString(string: numeral.label, attributes: [
                .font: numeralFont, .foregroundColor: look.highContrast ? NSColor.labelColor : .secondaryLabelColor,
            ])
            let p = point(angle(Double(numeral.minuteOfDay)), numeralRadius)
            if let period = numeral.period {
                // "6" over "AM" on the left, "6" over "PM" on the right, the pair centred on the point. The mark
                // says which half is which, so it is in the numerals' grey; its size keeps it below them.
                let mark = NSAttributedString(string: period, attributes: [
                    .font: periodFont, .kern: 0.6,
                    .foregroundColor: look.highContrast ? NSColor.labelColor : .secondaryLabelColor,
                ])
                let top = p.y - (numeralFont.capHeight + 3 + periodFont.capHeight) / 2
                drawText(label, centerX: p.x, baseline: top + numeralFont.capHeight)
                drawText(mark, centerX: p.x, baseline: top + numeralFont.capHeight + 3 + periodFont.capHeight)
            } else {
                drawText(label, centerX: p.x, baseline: p.y + numeralFont.capHeight / 2)
            }
        }
        drawSymbol("sun.max.fill", at: point(angle(720), numeralRadius), lit: active && covers(720), look)
        drawSymbol("moon.fill", at: point(angle(0), numeralRadius), lit: active && covers(0), look)
    }

    /// The arc runs past this time of day: the sun or the moon there lights up.
    private func covers(_ minuteOfDay: Double) -> Bool {
        DialFace.covers(minuteOfDay, sweep: shownLength, now: now, calendar: calendar)
    }

    /// The sun at noon or the moon at midnight, where the numerals 12 and 24 would be: a small monochrome SF Symbol
    /// in the numerals' grey, and in the accent colour once the arc runs past it (while the window looks active).
    private func drawSymbol(_ name: String, at c: CGPoint, lit: Bool, _ look: LimitLook) {
        let color: NSColor = lit ? .controlAccentColor : look.highContrast ? .labelColor : .secondaryLabelColor
        // Resolved here, in the dial's appearance. A palette colour's alpha counts twice when the symbol is drawn
        // (the numerals' 50 % grey would come out at 25 %): the palette gets the colour opaque, the drawing its alpha.
        let resolved = NSColor(cgColor: color.cgColor) ?? color
        let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [resolved.withAlphaComponent(1)]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        let size = image.size
        image.draw(in: NSRect(x: (c.x - size.width / 2).rounded(), y: (c.y - size.height / 2).rounded(),
                              width: size.width, height: size.height),
                   from: .zero, operation: .sourceOver, fraction: resolved.alphaComponent, respectFlipped: true,
                   hints: nil)
    }

    /// The time from now to the end: the accent colour along the track, square at now (the pointer) and round at
    /// the handle. In an inactive window it is grey, as a native slider's fill is there.
    private func drawArc(_ ctx: CGContext, active: Bool) {
        let a0 = startAngle, a1 = endAngle
        guard a1 - a0 > 0.0005 else { return }
        let accent = active ? NSColor.controlAccentColor.cgColor : Self.inactiveArcColor()
        ctx.saveGState()
        ctx.addArc(center: center, radius: trackRadius, startAngle: a0, endAngle: a1, clockwise: false)
        ctx.setStrokeColor(accent)
        ctx.setLineWidth(trackWidth)
        ctx.setLineCap(.butt)
        ctx.strokePath()
        ctx.setFillColor(accent)
        ctx.fillEllipse(in: circle(point(a1, trackRadius), trackWidth / 2))
        ctx.restoreGState()
    }

    /// The arc's grey in an inactive window: the tertiary label grey on the window's background, made opaque so
    /// that neither the track nor the stroke under the round end shows through it.
    private static func inactiveArcColor() -> CGColor {
        let grey = NSColor.tertiaryLabelColor
        guard let top = NSColor(cgColor: grey.cgColor)?.usingColorSpace(.sRGB),
              let bottom = NSColor(cgColor: NSColor.windowBackgroundColor.cgColor)?.usingColorSpace(.sRGB)
        else { return grey.cgColor }
        let alpha = top.alphaComponent
        func mix(_ over: CGFloat, _ under: CGFloat) -> CGFloat { over * alpha + under * (1 - alpha) }
        return CGColor(srgbRed: mix(top.redComponent, bottom.redComponent),
                       green: mix(top.greenComponent, bottom.greenComponent),
                       blue: mix(top.blueComponent, bottom.blueComponent), alpha: 1)
    }

    /// Now: a small pointer just outside the ring, at the arc's start.
    private func drawNow(_ ctx: CGContext, _ look: LimitLook) {
        let a = startAngle
        let outside = trackRadius + trackWidth / 2
        let tip = point(a, outside + 2.5)
        let side = CGPoint(x: -sin(a), y: cos(a))
        let base = point(a, outside + 9)
        ctx.saveGState()
        ctx.move(to: tip)
        ctx.addLine(to: CGPoint(x: base.x + 4 * side.x, y: base.y + 4 * side.y))
        ctx.addLine(to: CGPoint(x: base.x - 4 * side.x, y: base.y - 4 * side.y))
        ctx.closePath()
        ctx.setFillColor((look.highContrast ? NSColor.labelColor : .secondaryLabelColor).cgColor)
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// The current end is on the face: it is later than now and at most 24 hours away.
    var marksCurrentEnd: Bool {
        guard let end = currentEnd else { return false }
        return end > now && end.timeIntervalSince(now) <= 86_400
    }

    /// "Change Time Limit": a hollow ring in the label colour where the limit ends now (within the next 24 hours),
    /// on the track or on the arc.
    private func drawCurrentEnd(_ ctx: CGContext, _ look: LimitLook) {
        guard let end = currentEnd, marksCurrentEnd else { return }
        let p = point(angle(DialFace.minuteOfDay(of: end, calendar: calendar)), trackRadius)
        let width: CGFloat = look.highContrast ? 2.5 : 2
        ctx.saveGState()
        if look.dark {
            // The light ring would melt into a light accent (yellow, green, orange): a keyline of the window's
            // background on both sides sets it off the arc.
            ctx.setStrokeColor(NSColor.windowBackgroundColor.cgColor)
            ctx.setLineWidth(width + 2)
            ctx.strokeEllipse(in: circle(p, 5.5))
        }
        ctx.setStrokeColor(NSColor.labelColor.cgColor)
        ctx.setLineWidth(width)
        ctx.strokeEllipse(in: circle(p, 5.5))
        ctx.restoreGState()
    }

    /// The handle: a white knob with a soft shadow, as on the system's sliders and switches (white in both
    /// appearances); larger while dragged. With Increase Contrast it has a dark edge.
    private func drawHandle(_ ctx: CGContext, _ look: LimitLook) {
        let p = handleCenter
        let r = shownHandleRadius
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 3,
                      color: NSColor.shadowColor.withAlphaComponent(look.dark ? 0.5 : 0.3).cgColor)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: circle(p, r))
        ctx.restoreGState()
        let edge: CGFloat = look.highContrast ? 1 : 0.5
        ctx.setStrokeColor(NSColor.shadowColor.withAlphaComponent(look.highContrast ? 0.6 : 0.12).cgColor)
        ctx.setLineWidth(edge)
        ctx.strokeEllipse(in: circle(p, r - edge / 2))
    }

    /// The centre: the day, the end time large, the countdown, in the label colours.
    private func drawReadout(_ look: LimitLook) {
        let target = self.target
        let c = center
        let secondary: NSColor = look.highContrast ? .labelColor : .secondaryLabelColor
        let day = NSAttributedString(string: text.dialDayCaption(target: target, now: now), attributes: [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold), .kern: 1.4, .foregroundColor: secondary,
        ])
        let countdown = NSAttributedString(string: text.dialCountdown(target: target, now: now), attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: secondary,
        ])
        let timeFont = Self.timeFont
        let timeBaseline = c.y + timeFont.capHeight / 2 + 2
        drawText(day, centerX: c.x, baseline: timeBaseline - timeFont.capHeight - 12)
        drawText(timeText(target, look), centerX: c.x, baseline: timeBaseline)
        drawText(countdown, centerX: c.x, baseline: timeBaseline + 24)
    }

    static let timeFont = rounded(44, .light, monospacedDigits: true)
    static let periodFont = rounded(17, .medium)

    /// The end time as the locale writes it, the AM/PM marker smaller and grey; while typing, the minutes still to
    /// type dim, and so does an AM/PM that Doppio chose (not typed).
    private func timeText(_ target: Date, _ look: LimitLook) -> NSAttributedString {
        let string = text.dialTime(target)
        let result = NSMutableAttributedString(string: string, attributes: [
            .font: Self.timeFont, .foregroundColor: NSColor.labelColor,
        ])
        let dim: NSColor = look.highContrast ? .secondaryLabelColor : .tertiaryLabelColor
        if let periods {
            let units = string as NSString
            let guessed = typed.map { !$0.periodTyped(twelve: true) } == true
            for symbol in [periods.am, periods.pm] {
                let range = units.range(of: symbol)
                guard range.location != NSNotFound else { continue }
                result.addAttributes([.font: Self.periodFont,
                                      .foregroundColor: guessed ? dim : look.highContrast ? NSColor.labelColor : .secondaryLabelColor],
                                     range: range)
                // The space before (or after) the marker in the marker's size: "6:50 PM", not "6:50   PM".
                for neighbour in [range.location - 1, range.location + range.length] where neighbour >= 0 && neighbour < units.length {
                    if let scalar = Unicode.Scalar(units.character(at: neighbour)), scalar.properties.isWhitespace {
                        result.addAttribute(.font, value: Self.periodFont, range: NSRange(location: neighbour, length: 1))
                    }
                }
            }
        }
        if let typed, let minutes = Self.digitRuns(string).dropFirst().first {
            let pending = 2 - typed.minuteDigits(twelve: periods != nil)
            if pending > 0 {
                result.addAttribute(.foregroundColor, value: dim,
                                    range: NSRange(location: minutes.location + minutes.length - pending, length: pending))
            }
        }
        return result
    }

    /// The runs of digits in a formatted time: the hour, then the minutes.
    private static func digitRuns(_ string: String) -> [NSRange] {
        var runs: [NSRange] = []
        let units = Array(string.utf16)
        var index = 0
        while index < units.count {
            guard (48...57).contains(units[index]) else {
                index += 1
                continue
            }
            let start = index
            while index < units.count, (48...57).contains(units[index]) { index += 1 }
            runs.append(NSRange(location: start, length: index - start))
        }
        return runs
    }

    private func drawText(_ string: NSAttributedString, centerX: CGFloat, baseline: CGFloat) {
        let size = string.size()
        var ascender: CGFloat = 0
        string.enumerateAttribute(.font, in: NSRange(location: 0, length: string.length)) { font, _, _ in
            ascender = max(ascender, (font as? NSFont)?.ascender ?? 0)
        }
        string.draw(at: NSPoint(x: (centerX - size.width / 2).rounded(), y: baseline - ascender))
    }

    static func rounded(_ size: CGFloat, _ weight: NSFont.Weight, monospacedDigits: Bool = false) -> NSFont {
        var font = NSFont.systemFont(ofSize: size, weight: weight)
        if let descriptor = font.fontDescriptor.withDesign(.rounded), let roundedFont = NSFont(descriptor: descriptor, size: size) {
            font = roundedFont
        }
        if monospacedDigits {
            let descriptor = font.fontDescriptor.addingAttributes([.featureSettings: [[
                NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector,
            ]]])
            font = NSFont(descriptor: descriptor, size: size) ?? font
        }
        return font
    }

    // MARK: Focus

    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { true }
    /// The focus ring goes round the handle.
    override var focusRingMaskBounds: NSRect { circle(handleCenter, shownHandleRadius + 3) }
    override func drawFocusRingMask() {
        NSBezierPath(ovalIn: circle(handleCenter, shownHandleRadius + 1)).fill()
    }

    override func resignFirstResponder() -> Bool {
        endTyping()
        return super.resignFirstResponder()
    }

    override func resetCursorRects() {
        // AppKit may ask while the arc still slides or fills, and nothing asks again when it stops: the open
        // hand goes where the handle comes to rest.
        addCursorRect(circle(restingHandleCenter, handleRadius + 7), cursor: .openHand)
    }

    // MARK: Mouse and scroll wheel

    /// The dial's own circle: the ring and the now pointer. The pad round it shows the backdrop and works like it.
    private func onDial(_ p: CGPoint) -> Bool {
        hypot(p.x - center.x, p.y - center.y) <= Self.radius + 2
    }

    /// The first click into an inactive window only activates it on the dial, so no time changes by accident;
    /// in the pad it moves the window at once, as the backdrop does.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        guard let event else { return false }
        return !onDial(convert(event.locationInWindow, from: nil))
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        // The pad moves the window. It cannot do so by itself: the dial never moves the window
        // (mouseDownCanMoveWindow), so every press in its square comes here.
        guard onDial(p) else {
            window?.performDrag(with: event)
            return
        }
        window?.makeFirstResponder(self)
        let distance = hypot(p.x - center.x, p.y - center.y)
        let onHandle = hypot(p.x - handleCenter.x, p.y - handleCenter.y) <= grabRadius
        // The face round the readout (numerals, ticks, track) sets the time; the readout in the middle only takes
        // the focus.
        guard onHandle || (numeralRadius - 6...Self.radius + 2).contains(distance) else { return }
        endTyping()
        dragging = true
        NSCursor.closedHand.push()
        if onHandle {
            // Taken anywhere on the knob, the handle keeps its time and follows the pointer from there.
            stopAnimation()
            var offset = (minuteOfDay(at: p) - Double(value.minuteOfDay)).truncatingRemainder(dividingBy: 1440)
            if offset > 720 { offset -= 1440 } else if offset < -720 { offset += 1440 }
            grabOffset = offset
        } else {
            grabOffset = 0
            setTime(at: p, event: event, animated: true)
        }
        needsDisplay = true
        noteFocusRingMaskChanged()
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragging else { return }
        setTime(at: convert(event.locationInWindow, from: nil), event: event, animated: false)
    }

    override func mouseUp(with event: NSEvent) {
        guard dragging else { return }
        dragging = false
        NSCursor.pop()
        needsDisplay = true
        noteFocusRingMaskChanged()
    }

    /// The time under the pointer (less the grab offset), snapped to 5 minutes (1 with Option). Dragging may go
    /// round past now.
    private func setTime(at p: CGPoint, event: NSEvent, animated: Bool) {
        let step = event.modifierFlags.contains(.option) ? 1 : 5
        userSet(DialFace.snapped(minuteOfDay(at: p) - grabOffset, step: step), animated: animated)
        needsDisplay = true
    }

    /// The time of day at a point's angle on the face, in minutes (not snapped).
    private func minuteOfDay(at p: CGPoint) -> Double {
        DialFace.minuteOfDay(angle: Double(atan2(p.y - center.y, p.x - center.x)))
    }

    /// Up (or away, on a wheel) is later, whatever the scrolling direction setting: 5 minutes a notch or 12 points
    /// of a trackpad, 1 minute with Option. It stops at the range's ends.
    override func scrollWheel(with event: NSEvent) {
        var delta = event.scrollingDeltaY
        if event.isDirectionInvertedFromDevice { delta = -delta }
        let size = event.modifierFlags.contains(.option) ? 1 : 5
        if !event.hasPreciseScrollingDeltas {
            guard delta != 0 else { return }
            // One beep per run of notches against a range end, not one per notch; a pause starts a new run.
            if event.timestamp - lastNotch > 0.3 { scrollBeeped = false }
            lastNotch = event.timestamp
            if step(delta > 0 ? size : -size) {
                scrollBeeped = false
            } else if !scrollBeeped {
                scrollBeeped = true
                NSSound.beep()
            }
            return
        }
        // A flick's momentum would run on past the time the owner stopped at.
        guard event.momentumPhase.isEmpty else { return }
        if event.phase.contains(.began) {
            scrollCarry = 0
            scrollBeeped = false
        }
        scrollCarry += delta
        while abs(scrollCarry) >= 12 {
            let later = scrollCarry > 0
            scrollCarry -= later ? 12 : -12
            if !step(later ? size : -size) {
                if !scrollBeeped { NSSound.beep() }
                scrollBeeped = true
                scrollCarry = 0
            }
        }
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        // A new press may beep again; the repeats of a held key may not.
        if !event.isARepeat { pressBeeped = false }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.isDisjoint(with: [.command, .control]) else { return super.keyDown(with: event) }
        let arrow = flags.contains(.shift) ? 60 : flags.contains(.option) ? 1 : 5
        switch event.specialKey {
        case .rightArrow?, .upArrow?: return beepUnless(step(arrow))
        case .leftArrow?, .downArrow?: return beepUnless(step(-arrow))
        case .pageUp?: return beepUnless(step(60))
        case .pageDown?: return beepUnless(step(-60))
        case .home?: return beepUnless(jump(to: MenuText.windowEarliest(now: now, calendar: calendar)))
        case .end?: return beepUnless(jump(to: MenuText.windowLatest(now: now, calendar: calendar)))
        case .carriageReturn?, .enter?, .newline?:
            endTyping()
            onReturn?()
            return
        case .delete?, .backspace?:
            if typed != nil { return backspace() }
        default:
            if event.charactersIgnoringModifiers == "\u{1b}" {
                onEscape?()
                return
            }
            if let key = event.charactersIgnoringModifiers?.lowercased(), key.count == 1, let character = key.first,
               type(character) {
                return
            }
        }
        super.keyDown(with: event)
    }

    private func beepUnless(_ moved: Bool) {
        if !moved { refuse() }
    }

    /// A key that does nothing here (a range end, a digit no time can take): one beep per press, not one for every
    /// repeat of a held key.
    private func refuse() {
        guard !pressBeeped else { return }
        pressBeeped = true
        NSSound.beep()
    }

    /// A digit or an AM/PM letter: false when it cannot be part of a time.
    private func type(_ character: Character) -> Bool {
        let twelve = periods != nil
        if let digit = character.wholeNumberValue, character.isASCII {
            var next = typed ?? TypedTime(before: value)
            guard next.add(digit, twelve: twelve) else {
                refuse()
                return true
            }
            typed = next
        } else if let periods, let pm = Self.periodLetter(character, periods) {
            guard var next = typed else {
                // Not typing: the time stays and moves to AM or PM.
                userSet(ClockTime(hour: value.hour % 12 + (pm ? 12 : 0), minute: value.minute), animated: true)
                return true
            }
            next.pm = pm
            typed = next
        } else {
            return false
        }
        if let typed, let time = typed.time(twelve: twelve, nearest: sooner) {
            stopAnimation()
            userSet(time, animated: false)
        }
        needsDisplay = true
        restartTypingTimer()
        return true
    }

    private func backspace() {
        guard var next = typed else { return }
        next.removeLast()
        if next.isEmpty {
            // Past the first digit: the time from before typing comes back.
            endTyping()
            userSet(next.before, animated: true)
        } else {
            typed = next
            if let time = next.time(twelve: periods != nil, nearest: sooner) { userSet(time, animated: false) }
            restartTypingTimer()
        }
        needsDisplay = true
    }

    /// "a" or "p" (the first letter of the locale's AM and PM): true for PM.
    private static func periodLetter(_ character: Character, _ periods: (am: String, pm: String)) -> Bool? {
        let am = periods.am.lowercased().first, pm = periods.pm.lowercased().first
        guard am != pm else { return nil }
        return character == pm ? true : character == am ? false : nil
    }

    /// Of two clock times, the one that comes first from now.
    private func sooner(_ a: ClockTime, _ b: ClockTime) -> ClockTime {
        MenuText.windowSooner(a, b, now: now, calendar: calendar)
    }

    private func restartTypingTimer() {
        typingEnd?.invalidate()
        let timer = Timer(timeInterval: 2.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.endTyping() }
        }
        RunLoop.main.add(timer, forMode: .common)
        typingEnd = timer
    }

    private func endTyping() {
        typingEnd?.invalidate()
        typingEnd = nil
        guard typed != nil else { return }
        typed = nil
        needsDisplay = true
    }

    // MARK: Motion

    private func animate(from: Double, to: Double, duration: CFTimeInterval) {
        shownSweep = from
        animation = (from, to, CACurrentMediaTime(), duration)
        if link == nil {
            let link = displayLink(target: self, selector: #selector(animationFrame(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    @objc private func animationFrame(_ link: CADisplayLink) {
        guard let animation else { return stopAnimation() }
        let t = min(1, (CACurrentMediaTime() - animation.start) / animation.duration)
        let eased = 1 - pow(1 - t, 3)
        shownSweep = animation.from + (animation.to - animation.from) * eased
        needsDisplay = true
        noteFocusRingMaskChanged()
        if t >= 1 { stopAnimation() }
    }

    private func stopAnimation() {
        link?.invalidate()
        link = nil
        animation = nil
        shownSweep = nil
        needsDisplay = true
    }

    // MARK: Accessibility: one adjustable slider

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .slider }
    override func isAccessibilityEnabled() -> Bool { true }
    override func accessibilityLabel() -> String? { text.limitWindowFieldLabel }
    override func accessibilityHelp() -> String? { text.dialHelp }
    /// Minutes from now to the end, rounded up (1 to 1440); VoiceOver says the description.
    override func accessibilityValue() -> Any? {
        NSNumber(value: min(1440, max(1, Int((target.timeIntervalSince(now) / 60).rounded(.up)))))
    }
    override func accessibilityValueDescription() -> String? { text.spokenDialValue(target: target, now: now) }
    override func accessibilityMinValue() -> Any? { NSNumber(value: 1) }
    override func accessibilityMaxValue() -> Any? { NSNumber(value: 1440) }
    override func accessibilityPerformIncrement() -> Bool { step(5) }
    override func accessibilityPerformDecrement() -> Bool { step(-5) }
}
