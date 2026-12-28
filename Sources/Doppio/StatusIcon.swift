// StatusIcon.swift: Doppio's cup glyphs, drawn in code after the app icon's glass espresso cup
// (scripts/icon.swift): a tapered glass with an elliptical rim, a thick base and a round handle on the right,
// coffee below a band of clear glass, two wisps of steam.
//
// One family in three sizes:
// - the status item, a 22 × 22 pt template: StatusIcon.apply(to:icon:description:accessibilityLabel:),
//   or StatusIcon.image(mode:badge:) for the image alone;
// - the menu header, a 26 pt circle: StatusHeaderGlyph;
// - the two mode commands, 16 pt templates: StatusIcon.menuImage(steaming:).
//
// State is shape and fill, never colour. Off is an empty glass; Stay Awake is the glass filled with coffee
// and steaming. A 5 pt dot (unread notice) and a "!" in a 7.5 pt disc (a problem that needs action) are cut out of
// the cup's top-right corner (.destinationOut, then an even-odd fill), so they survive template tinting. Connecting
// is the Normal glyph dimmed by the button's appearsDisabled. There is no moon: in the menu bar a moon means Focus
// or Do Not Disturb.
//
// The drawing handler runs once per backing scale, on any thread, and reads only value types. At 1x the walls
// stand upright and every line falls on whole pixels; at 2x the glass keeps the icon's taper.
// Nothing here decides state or words it: DoppioMenu does (IconState, Header.Glyph, MenuText). The status item's
// tooltip and VoiceOver label come from MenuContent; the other images are decoration.

import AppKit
import DoppioMenu
import SwiftUI

enum StatusIcon {
    /// The status-item image. It fills NSStatusItem.squareLength (22 pt) and centres the cup, so it sits right
    /// whether the button centres the image or its alignment rect.
    static let barSize = NSSize(width: 22, height: 22)
    /// Menu item images, the size of the SF Symbols next to them.
    static let menuSize = NSSize(width: 16, height: 16)
    /// The cup inside the 26 pt header circle.
    static let headerSize = NSSize(width: 18, height: 18)

    /// Sets the status button: the image, the dimming while connecting (at most 10 s), the tooltip and the
    /// VoiceOver label. `description` is the status as shown, e.g. "Doppio – Stay Awake until 6:50 PM";
    /// `accessibilityLabel` the same in spoken words, "Doppio – Stay Awake is on until 6:50 PM".
    @MainActor
    static func apply(to button: NSStatusBarButton, icon: IconState, description: String, accessibilityLabel: String) {
        button.image = image(mode: icon.mode, badge: icon.badge, accessibilityDescription: accessibilityLabel)
        button.appearsDisabled = icon.connecting
        button.toolTip = description
        button.setAccessibilityLabel(accessibilityLabel)
    }

    /// The status-item image: a template (black and clear) that the menu bar tints.
    static func image(mode: IconState.Mode, badge: IconState.Badge = .none,
                      accessibilityDescription: String? = nil) -> NSImage {
        let image = NSImage(size: barSize, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            CupArt.drawBar(ctx, mode: mode, badge: badge)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
    }

    /// A 16 pt template for the mode commands: the steaming cup for "Turn On Stay Awake", the empty one for
    /// "Turn Off Stay Awake", outlined like the other menu images. Decoration: the titles carry the meaning.
    static func menuImage(steaming: Bool) -> NSImage {
        let image = NSImage(size: menuSize, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            CupArt.drawCentred(ctx, size: .menu, canvas: menuSize, filled: false, steaming: steaming)
            return true
        }
        image.isTemplate = true
        return image
    }

    /// The cup for the header circle (template): the empty glass, or the full steaming one.
    static func headerImage(awake: Bool) -> NSImage {
        let image = NSImage(size: headerSize, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            CupArt.drawCentred(ctx, size: .header, canvas: headerSize, filled: awake, steaming: awake)
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// The header glyph, a 26 pt circle. Off: the empty cup on systemFill. Stay Awake: the white steaming cup
/// on the accent colour. Unknown: "?" on systemFill. Connecting: a small progress indicator, at rest with Reduce
/// Motion. With Increase Contrast the circle gets a 1 pt outline in separatorColor. VoiceOver reads the header's
/// text instead (HeaderHostingView).
struct StatusHeaderGlyph: View {
    let glyph: Header.Glyph
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(glyph == .awake ? Color(nsColor: .controlAccentColor) : Color(nsColor: .systemFill))
            if contrast == .increased {
                Circle().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            }
            symbol
        }
        .frame(width: 26, height: 26)
    }

    @ViewBuilder private var symbol: some View {
        switch glyph {
        case .normal:
            Image(nsImage: StatusIcon.headerImage(awake: false))
                .renderingMode(.template)
                .foregroundStyle(Color(nsColor: .labelColor))
        case .awake:
            Image(nsImage: StatusIcon.headerImage(awake: true))
                .renderingMode(.template)
                .foregroundStyle(.white)
        case .unknown:
            Image(systemName: "questionmark")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color(nsColor: .secondaryLabelColor))
        case .connecting:
            if reduceMotion {
                RestingSpinner().foregroundStyle(Color(nsColor: .secondaryLabelColor))
            } else {
                ProgressView().controlSize(.small)
            }
        }
    }
}

/// The progress indicator at rest (Reduce Motion): eight spokes fading round the clock, 13 pt.
private struct RestingSpinner: View {
    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                Capsule()
                    .opacity(0.25 + 0.75 * Double(i) / 7)
                    .frame(width: 1.75, height: 3.9)
                    .offset(y: -3.9)
                    .rotationEffect(.degrees(Double(i) * 45))
            }
        }
        .frame(width: 13, height: 13)
    }
}

// MARK: - Drawing

/// The three sizes of the cup; heights run from the top of the rim to the outer bottom.
private enum CupSize {
    case bar, header, menu

    var height: CGFloat {
        switch self {
        case .bar: 11
        case .header, .menu: 9
        }
    }
}

/// One cup at one device scale, in points, y down. Proportions come from scripts/icon.swift, where the glass is
/// 306 units from rim to bottom, 332 wide at the rim and 276 at the bottom, with a 44-unit fillet, a 44-unit base,
/// the crema 94 units below the rim, and a handle made of the same two curves.
private struct Cup {
    let px: CGFloat           // one device pixel
    let hinted: Bool          // 1x: upright walls, whole-pixel lines and edges
    let height: CGFloat
    let rimWidth: CGFloat
    let rimHalf: CGFloat      // half the height of the rim ellipse, outer edge
    let line: CGFloat
    let steamLine: CGFloat
    let steamHeight: CGFloat
    let steamGap: CGFloat
    var left: CGFloat = 0     // outer left edge of the rim
    var top: CGFloat = 0      // top of the rim

    static let rimRatio: CGFloat = 332.0 / 306.0
    static let bottomRatio: CGFloat = 276.0 / 306.0
    static let filletRatio: CGFloat = 44.0 / 306.0
    static let baseRatio: CGFloat = 44.0 / 306.0
    static let cremaRatio: CGFloat = 94.0 / 306.0
    /// How far the handle's centreline reaches past the rim, in cup heights.
    static let handleReach: CGFloat = 0.2876

    init(size: CupSize, scale: CGFloat) {
        px = 1 / scale
        hinted = scale < 1.5
        height = size.height
        rimWidth = hinted ? (height * Self.rimRatio).rounded() : height * Self.rimRatio
        line = hinted ? 1 : min(1.25, max(1, height * 0.118))
        steamLine = hinted ? 1 : line * 0.9
        // The icon looks onto the rim at a shallow angle; a small glyph needs a deeper ellipse to show the mouth.
        rimHalf = hinted ? 2 : height * 0.18
        steamHeight = hinted ? 4 : height * 0.4
        steamGap = hinted ? 1 : height * 0.07
    }

    var bottom: CGFloat { top + height }
    var cx: CGFloat { left + rimWidth / 2 }
    var shoulder: CGFloat { top + rimHalf }
    /// From the rim's left edge to the handle's outer edge.
    var width: CGFloat { rimWidth + Self.handleReach * height + line / 2 }

    func snap(_ v: CGFloat) -> CGFloat { (v / px).rounded() * px }

    /// Outer half-width at y: the icon's taper from the rim's widest line to the bottom plane, upright at 1x.
    private func half(_ y: CGFloat) -> CGFloat {
        guard !hinted else { return rimWidth / 2 }
        let t = (y - shoulder) / (bottom - shoulder)
        return rimWidth / 2 * (1 + (Self.bottomRatio / Self.rimRatio - 1) * t)
    }

    private func stroked(_ p: CGPath, _ w: CGFloat) -> CGPath {
        p.copy(strokingWithWidth: w, lineCap: .round, lineJoin: .round, miterLimit: 10)
    }

    /// The walls and the bottom as a U, `inset` from the silhouette, from y0 down.
    private func walls(inset i: CGFloat, from y0: CGFloat, closed: Bool) -> CGMutablePath {
        let yBottom = bottom - i
        let fillet = max(0.4, height * Self.filletRatio - i)
        let p = CGMutablePath()
        p.move(to: CGPoint(x: cx - half(y0) + i, y: y0))
        p.addArc(tangent1End: CGPoint(x: cx - half(bottom) + i, y: yBottom),
                 tangent2End: CGPoint(x: cx + half(bottom) - i, y: yBottom), radius: fillet)
        p.addArc(tangent1End: CGPoint(x: cx + half(bottom) - i, y: yBottom),
                 tangent2End: CGPoint(x: cx + half(y0) - i, y: y0), radius: fillet)
        p.addLine(to: CGPoint(x: cx + half(y0) - i, y: y0))
        if closed { p.closeSubpath() }
        return p
    }

    /// The inside of the glass, open above the rim.
    private var cavity: CGPath { walls(inset: line, from: top - 8, closed: true) }

    /// What a fill inside the glass may cover: up to the middle of the walls, so it fuses with them without
    /// a hairline seam.
    private var interior: CGPath { walls(inset: line / 2, from: top - 8, closed: true) }

    private func band(_ y0: CGFloat, _ y1: CGFloat) -> CGPath {
        CGPath(rect: CGRect(x: left - 10, y: y0, width: rimWidth + 20, height: y1 - y0), transform: nil)
    }

    /// The rim: an ellipse at 2x; at 1x a capsule whose long sides fall on whole pixels.
    private var rim: CGPath {
        let rect = CGRect(x: cx - rimWidth / 2 + line / 2, y: top + line / 2, width: rimWidth - line, height: 2 * rimHalf - line)
        if hinted {
            let r = rect.height / 2
            return CGPath(roundedRect: rect, cornerWidth: min(r * 1.6, rect.width / 2), cornerHeight: r, transform: nil)
        }
        return CGPath(ellipseIn: rect, transform: nil)
    }

    private var baseTop: CGFloat { snap(bottom - max(line * 1.7, height * Self.baseRatio + line / 2)) }

    /// The empty glass: rim, walls and the thick base.
    var glass: CGPath {
        stroked(walls(inset: line / 2, from: shoulder, closed: false), line)
            .union(stroked(rim, line))
            .union(interior.intersection(band(baseTop, bottom + 1)))
    }

    /// The handle: the icon's loop, fused to the wall and stopped at the inner wall. At 1x a D of whole-pixel
    /// lines, so its outer edge stays sharp.
    var handle: CGPath {
        let edge = cx + half(shoulder)
        let p = CGMutablePath()
        if hinted {
            let right = (edge + Self.handleReach * height).rounded(.down) + 0.5
            let upper = (shoulder + 0.13 * height).rounded(.down) + 0.5
            let lower = (shoulder + 0.70 * height).rounded(.down) + 0.5
            p.move(to: CGPoint(x: edge - 1, y: upper))
            p.addArc(tangent1End: CGPoint(x: right, y: upper), tangent2End: CGPoint(x: right, y: lower), radius: 1.5)
            p.addArc(tangent1End: CGPoint(x: right, y: lower), tangent2End: CGPoint(x: edge - 1, y: lower), radius: 1.5)
            p.addLine(to: CGPoint(x: edge - 1, y: lower))
            return p.copy(strokingWithWidth: line, lineCap: .butt, lineJoin: .miter, miterLimit: 10).subtracting(cavity)
        }
        // the loop's outer edge on a pixel boundary
        let reach = (snap(edge + Self.handleReach * height + line / 2) - line / 2 - edge) / height
        func pt(_ dx: CGFloat, _ dy: CGFloat) -> CGPoint { CGPoint(x: edge + dx * height, y: shoulder + dy * height) }
        p.move(to: pt(-0.0654, 0.1438))
        p.addCurve(to: pt(reach, 0.4314), control1: pt(0.170, 0.0784), control2: pt(reach, 0.2288))
        p.addCurve(to: pt(-0.12, 0.7386), control1: pt(reach, 0.6275), control2: pt(0.1373, 0.7582))
        return stroked(p, line).subtracting(cavity)
    }

    /// The coffee seen through the glass: from the crema line, kept below the rim so clear glass shows, down to
    /// the base. At 2x a hairline of clear glass parts it from the base: the icon's bright lens.
    var coffee: CGPath {
        let clear: CGFloat = hinted ? 1 : 0.75
        let level = max(snap(top + height * Self.cremaRatio + rimHalf / 2), snap(top + 2 * rimHalf + clear))
        let lower = hinted ? baseTop : baseTop - max(px, 0.5)
        return interior.intersection(band(level, lower))
    }

    /// Two wisps over the rim, the left one taller, as in the icon: S curves that thin out as they rise.
    /// At 1x each wisp is a one-pixel arc.
    var steam: CGPath {
        let p = CGMutablePath()
        let spread = height * 0.21
        let base = top - steamGap
        for (dx, h) in [(-spread, steamHeight), (spread, steamHeight * 0.84)] as [(CGFloat, CGFloat)] {
            if hinted {
                let x = (cx + dx).rounded(.down)
                for row in 0..<4 {
                    let bowed = row == 1 || row == 2
                    p.addRect(CGRect(x: x + (bowed ? 1 : 0), y: base - CGFloat(row + 1), width: 1, height: 1))
                }
            } else {
                p.addPath(Self.wisp(x: snap(cx + dx), base: base, height: h, sway: height * 0.15,
                                    lean: dx < 0 ? -0.35 : 0.35, from: steamLine * 1.05, to: steamLine * 0.5))
            }
        }
        return p
    }

    /// A tapering S: a cubic from (x, base) up to (x + lean, base - height), outlined, with round ends.
    private static func wisp(x: CGFloat, base: CGFloat, height h: CGFloat, sway a: CGFloat, lean: CGFloat,
                             from w0: CGFloat, to w1: CGFloat) -> CGPath {
        let p0 = CGPoint(x: x, y: base - w0 / 2)
        let p3 = CGPoint(x: x + lean, y: base - h + w1 / 2)
        let c1 = CGPoint(x: x + a, y: p0.y + (p3.y - p0.y) * 0.35)
        let c2 = CGPoint(x: x + lean - a, y: p0.y + (p3.y - p0.y) * 0.65)
        func point(_ t: CGFloat) -> CGPoint {
            let u = 1 - t
            let (b0, b1, b2, b3) = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
            return CGPoint(x: b0 * p0.x + b1 * c1.x + b2 * c2.x + b3 * p3.x, y: b0 * p0.y + b1 * c1.y + b2 * c2.y + b3 * p3.y)
        }
        let n = 40
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0...n {
            let t = CGFloat(i) / CGFloat(n)
            let a = point(max(0, t - 0.01)), b = point(min(1, t + 0.01))
            var nx = a.y - b.y, ny = b.x - a.x
            let len = max(1e-6, (nx * nx + ny * ny).squareRoot())
            nx /= len
            ny /= len
            let hw = (w0 + (w1 - w0) * t) / 2
            let c = point(t)
            left.append(CGPoint(x: c.x + nx * hw, y: c.y + ny * hw))
            right.append(CGPoint(x: c.x - nx * hw, y: c.y - ny * hw))
        }
        let body = CGMutablePath()
        body.addLines(between: left + right.reversed())
        body.closeSubpath()
        body.addEllipse(in: CGRect(x: p0.x - w0 / 2, y: p0.y - w0 / 2, width: w0, height: w0))
        body.addEllipse(in: CGRect(x: p3.x - w1 / 2, y: p3.y - w1 / 2, width: w1, height: w1))
        return body.normalized()
    }
}

private enum CupArt {
    static func deviceScale(_ ctx: CGContext) -> CGFloat {
        let m = ctx.userSpaceToDeviceSpaceTransform
        return max(1, abs(m.a * m.d - m.b * m.c).squareRoot())
    }

    static func fill(_ ctx: CGContext, _ path: CGPath) {
        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.addPath(path)
        ctx.fillPath()
    }

    /// The status item: the cup centred (half a point low, so the steam has room above it), the badge in the
    /// top-right corner.
    static func drawBar(_ ctx: CGContext, mode: IconState.Mode, badge: IconState.Badge) {
        let canvas = StatusIcon.barSize
        var cup = Cup(size: .bar, scale: deviceScale(ctx))
        cup.left = cup.snap((canvas.width - cup.width) / 2)
        cup.top = cup.snap((canvas.height + cup.height) / 2 + 0.5) - cup.height
        var shape = cup.glass.union(cup.handle)
        if mode == .awake { shape = shape.union(cup.coffee).union(cup.steam) }
        fill(ctx, shape)
        guard badge != .none else { return }

        // A disc an odd number of pixels across centres on a pixel, so a one-pixel "!" stays sharp at 1x.
        let r: CGFloat = badge == .alert ? (cup.hinted ? 3.5 : 3.75) : 2.5
        let corner = CGPoint(x: canvas.width - 3.75, y: cup.top - 0.6)
        let centre = badge == .alert ? corner : CGPoint(x: corner.x + 1, y: corner.y - 1)
        let odd = Int((2 * r / cup.px).rounded()) % 2 == 1
        func place(_ v: CGFloat) -> CGFloat { odd ? ((v / cup.px - 0.5).rounded() + 0.5) * cup.px : cup.snap(v) }
        let c = CGPoint(x: place(centre.x), y: place(centre.y))

        let hole = r + 1
        ctx.setBlendMode(.destinationOut)
        ctx.fillEllipse(in: CGRect(x: c.x - hole, y: c.y - hole, width: 2 * hole, height: 2 * hole))
        ctx.setBlendMode(.normal)

        let mark = CGMutablePath()
        mark.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        if badge == .alert {
            let w: CGFloat = cup.hinted ? 1 : 1.5
            let stemTop = cup.snap(c.y - r * 0.66)
            let stemBottom = cup.snap(c.y + r * 0.14)
            let round = cup.hinted ? 0 : w / 2
            mark.addRoundedRect(in: CGRect(x: c.x - w / 2, y: stemTop, width: w, height: stemBottom - stemTop),
                                cornerWidth: round, cornerHeight: round)
            let dotTop = stemBottom + (cup.hinted ? 1 : 0.75)
            if cup.hinted {
                mark.addRect(CGRect(x: c.x - 0.5, y: dotTop, width: 1, height: 1))
            } else {
                mark.addEllipse(in: CGRect(x: c.x - w / 2, y: dotTop, width: w, height: w))
            }
        }
        ctx.addPath(mark)
        ctx.fillPath(using: .evenOdd)
    }

    /// A cup centred on its ink, steam included, in `canvas`.
    static func drawCentred(_ ctx: CGContext, size: CupSize, canvas: CGSize, filled: Bool, steaming: Bool) {
        var cup = Cup(size: size, scale: deviceScale(ctx))
        cup.left = cup.snap((canvas.width - cup.width) / 2)
        let above = steaming ? cup.steamGap + cup.steamHeight : 0
        cup.top = cup.snap((canvas.height + cup.height + above) / 2) - cup.height
        var shape = cup.glass.union(cup.handle)
        if filled { shape = shape.union(cup.coffee) }
        if steaming { shape = shape.union(cup.steam) }
        fill(ctx, shape)
    }
}
