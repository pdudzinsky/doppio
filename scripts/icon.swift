// icon.swift: draws the Doppio app icon, a clear glass of espresso with steam on a night-blue field.
//
//   swiftc -O scripts/icon.swift -o icon && ./icon AppIcon.iconset && iconutil -c icns AppIcon.iconset -o AppIcon.icns
//   (`make icon` does this in .build and writes Resources/AppIcon.icns)
//
// Every PNG is drawn at its own pixel size on the macOS 26 grid: an opaque 824 x 824 body at (100, 100) on 1024
// with continuous corners and no baked shadow (the system adds its own and drops a baked one). icon_16x16.png and
// icon_32x32.png are left out on purpose: iconutil stores them as raw ARGB (ic04, ic05), which macOS 26 shows on a
// grey platter. Without them the system draws 16 and 32 pt at 1x from icon_128x128.png.

import Foundation
import CoreGraphics
import ImageIO

// MARK: - Colour

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func hex(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
    let r = CGFloat((v >> 16) & 0xff) / 255
    let g = CGFloat((v >> 8) & 0xff) / 255
    let b = CGFloat(v & 0xff) / 255
    return CGColor(colorSpace: sRGB, components: [r, g, b, a])!
}

func white(_ a: CGFloat) -> CGColor { hex(0xFFFFFF, a) }

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: sRGB, colors: stops.map { $0.1 } as CFArray, locations: stops.map { $0.0 })!
}

func solid(_ c: CGColor) -> CGGradient { gradient([(0, c), (1, c)]) }

// MARK: - Drawing helpers

func with(_ ctx: CGContext, _ body: () -> Void) {
    ctx.saveGState()
    body()
    ctx.restoreGState()
}

func clip(_ ctx: CGContext, _ path: CGPath, evenOdd: Bool = false) {
    ctx.addPath(path)
    ctx.clip(using: evenOdd ? .evenOdd : .winding)
}

func fill(_ ctx: CGContext, _ path: CGPath, _ color: CGColor, evenOdd: Bool = false) {
    ctx.addPath(path)
    ctx.setFillColor(color)
    ctx.fillPath(using: evenOdd ? .evenOdd : .winding)
}

func linear(_ ctx: CGContext, _ g: CGGradient, _ a: CGPoint, _ b: CGPoint) {
    ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

/// Radial gradient squashed vertically by `ratio` (an ellipse of radii rx, rx * ratio).
func elliptical(_ ctx: CGContext, _ g: CGGradient, center c: CGPoint, rx: CGFloat, ratio: CGFloat) {
    with(ctx) {
        ctx.translateBy(x: c.x, y: c.y)
        ctx.scaleBy(x: 1, y: ratio)
        ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: rx,
                               options: [.drawsAfterEndLocation])
    }
}

func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: 2 * rx, height: 2 * ry), transform: nil)
}

func polygon(_ pts: [CGPoint]) -> CGPath {
    let p = CGMutablePath()
    p.addLines(between: pts)
    p.closeSubpath()
    return p
}

/// The band between `a` and `b` units inside the edge of `path` (callers clip to the inside).
/// Boolean operations keep it free of the self-overlaps that stroke outlines have at every vertex.
func innerBand(_ path: CGPath, _ a: CGFloat, _ b: CGFloat) -> CGPath {
    let outer = path.copy(strokingWithWidth: 2 * b, lineCap: .round, lineJoin: .round, miterLimit: 10).normalized()
    guard a > 0 else { return outer }
    return outer.subtracting(path.copy(strokingWithWidth: 2 * a, lineCap: .round, lineJoin: .round, miterLimit: 10))
}

// MARK: - Level of detail

/// Design space: the body is 824 x 824 units, y grows downward, 1 unit = 1 px at 1024.
let D: CGFloat = 824

struct Detail {
    var px: CGFloat        // device pixels per design unit at the current transform
    let bodyPx: CGFloat    // the body's size in device pixels
    var tiny: Bool { bodyPx < 40 }     // the 32 px icon
    var small: Bool { bodyPx < 80 }    // 64 px and below
    /// A length of `units` design units, but never thinner than `minPx` device pixels.
    func w(_ units: CGFloat, min minPx: CGFloat) -> CGFloat { max(units, minPx / px) }
}

func devicePx(_ ctx: CGContext) -> CGFloat {
    let m = ctx.userSpaceToDeviceSpaceTransform
    return abs(m.a * m.d - m.b * m.c).squareRoot()
}

// MARK: - Soft masks (a Gaussian-like blur for steam and highlights)

func boxBlur3(_ p: UnsafeMutablePointer<UInt8>, _ w: Int, _ h: Int, _ bpr: Int, sigma: Double) {
    let ideal = (12 * sigma * sigma / 3 + 1).squareRoot()
    let rad = Int(((ideal - 1) / 2).rounded())
    guard rad > 0 else { return }
    var a = [Float](repeating: 0, count: w * h)
    for y in 0..<h { for x in 0..<w { a[y * w + x] = Float(p[y * bpr + x]) } }
    var line = [Float](repeating: 0, count: max(w, h) + 1)
    let norm = 1 / Float(2 * rad + 1)
    for _ in 0..<3 {
        for y in 0..<h {
            line[0] = 0
            for x in 0..<w { line[x + 1] = line[x] + a[y * w + x] }
            for x in 0..<w { a[y * w + x] = (line[min(w, x + rad + 1)] - line[max(0, x - rad)]) * norm }
        }
        for x in 0..<w {
            line[0] = 0
            for y in 0..<h { line[y + 1] = line[y] + a[y * w + x] }
            for y in 0..<h { a[y * w + x] = (line[min(h, y + rad + 1)] - line[max(0, y - rad)]) * norm }
        }
    }
    for y in 0..<h { for x in 0..<w { p[y * bpr + x] = UInt8(max(0, min(255, a[y * w + x] + 0.5))) } }
}

/// Draws `shape` (white, design units) into a grey mask at device resolution, blurs it by `sigma`
/// design units and intersects the clip with it. Everything drawn afterwards is softly masked.
func clipToSoftMask(_ ctx: CGContext, _ d: Detail, region: CGRect, sigma: CGFloat, _ shape: (CGContext) -> Void) {
    let pad = sigma * 3 + 2 / d.px
    let r = region.insetBy(dx: -pad, dy: -pad)
    let w = max(2, Int((r.width * d.px).rounded(.up)))
    let h = max(2, Int((r.height * d.px).rounded(.up)))
    guard let m = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
    else { return }
    m.setFillColor(gray: 0, alpha: 1)
    m.fill(CGRect(x: 0, y: 0, width: w, height: h))
    m.translateBy(x: 0, y: CGFloat(h))
    m.scaleBy(x: CGFloat(w) / r.width, y: -CGFloat(h) / r.height)
    m.translateBy(x: -r.minX, y: -r.minY)
    m.setFillColor(gray: 1, alpha: 1)
    m.setStrokeColor(gray: 1, alpha: 1)
    shape(m)
    if let data = m.data {
        boxBlur3(data.assumingMemoryBound(to: UInt8.self), w, h, m.bytesPerRow, sigma: Double(sigma * d.px))
    }
    guard let img = m.makeImage() else { return }
    // The design space is y-down; flip locally so the mask lands upright.
    ctx.translateBy(x: r.minX, y: r.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.clip(to: CGRect(x: 0, y: 0, width: r.width, height: r.height), mask: img)
    ctx.scaleBy(x: 1, y: -1)
    ctx.translateBy(x: -r.minX, y: -r.maxY)
}

/// Fills `shape` softened by `sigma` with a vertical gradient running from y0 to y1.
func softFill(_ ctx: CGContext, _ d: Detail, _ shape: CGPath, sigma: CGFloat, _ g: CGGradient, y0: CGFloat, y1: CGFloat) {
    with(ctx) {
        clipToSoftMask(ctx, d, region: shape.boundingBoxOfPath, sigma: sigma) { m in
            m.addPath(shape)
            m.fillPath()
        }
        linear(ctx, g, CGPoint(x: 0, y: y0), CGPoint(x: 0, y: y1))
    }
}

/// Strokes `path` softened by `sigma`, in a single colour.
func softStroke(_ ctx: CGContext, _ d: Detail, _ path: CGPath, width: CGFloat, sigma: CGFloat, _ color: CGColor) {
    with(ctx) {
        clipToSoftMask(ctx, d, region: path.boundingBoxOfPath.insetBy(dx: -width, dy: -width), sigma: sigma) { m in
            m.addPath(path)
            m.setLineWidth(width)
            m.setLineCap(.round)
            m.setLineJoin(.round)
            m.strokePath()
        }
        ctx.setFillColor(color)
        ctx.fill(CGRect(x: -100, y: -100, width: D + 200, height: D + 200))
    }
}

// MARK: - Cup geometry: a glass of revolution seen from slightly above

struct Cup {
    var cx: CGFloat
    var e: CGFloat          // minor / major axis of a horizontal circle's projection (view tilt)
    var top: CGFloat        // y of the rim plane
    var bottom: CGFloat     // y of the bottom plane
    var rTop: CGFloat
    var rBottom: CGFloat    // radius at the bottom plane before the fillet
    var fillet: CGFloat     // rounding of the bottom edge

    var slope: CGFloat { (rBottom - rTop) / (bottom - top) }
    var phi0: CGFloat { asin(max(-1, min(1, -e * slope))) }

    func r(_ y: CGFloat) -> CGFloat {
        let lin = rTop + slope * (y - top)
        let fs = bottom - fillet
        if y <= fs { return lin }
        let dy = min(y - fs, fillet)
        return lin - fillet + (fillet * fillet - dy * dy).squareRoot()
    }

    func point(_ y: CGFloat, _ phi: CGFloat) -> CGPoint {
        let rr = r(y)
        return CGPoint(x: cx + rr * cos(phi), y: y + e * rr * sin(phi))
    }

    func inset(wall: CGFloat, base: CGFloat, fillet f: CGFloat) -> Cup {
        let b = bottom - base
        return Cup(cx: cx, e: e, top: top, bottom: b, rTop: rTop - wall, rBottom: rTop - wall + slope * (b - top), fillet: f)
    }

    /// Right half of the silhouette (the envelope of the horizontal sections) below plane y0,
    /// ending at the bottom centre.
    func rightSide(from y0: CGFloat) -> [CGPoint] {
        var pts: [CGPoint] = []
        let fs = bottom - fillet
        if y0 < fs { pts.append(point(y0, phi0)) }
        let n = 72
        for i in 0...n {
            let phi = phi0 + (CGFloat.pi / 2 - phi0) * CGFloat(i) / CGFloat(n)
            let q = (sin(phi) - sin(phi0)) / e
            let y = fs + fillet * q / (1 + q * q).squareRoot()
            if y >= y0 { pts.append(point(y, phi)) }
        }
        return pts
    }

    var lowestY: CGFloat { rightSide(from: top).last!.y }

    /// What lies below plane y0. With `front`, the plane's near edge bounds it (an opaque layer seen
    /// through the front wall); otherwise its far edge does (the whole section disc is visible).
    func region(from y0: CGFloat, front: Bool = false) -> CGPath {
        let right = rightSide(from: y0)
        let r0 = r(y0)
        let a0 = CGFloat.pi - phi0
        let a1 = front ? phi0 : 2 * CGFloat.pi + phi0
        var pts: [CGPoint] = []
        let n = 140
        for i in 0...n {
            let a = a0 + (a1 - a0) * CGFloat(i) / CGFloat(n)
            pts.append(CGPoint(x: cx + r0 * cos(a), y: y0 + e * r0 * sin(a)))
        }
        pts += right
        pts += right.reversed().map { CGPoint(x: 2 * cx - $0.x, y: $0.y) }
        return polygon(pts)
    }

    func disc(at y: CGFloat) -> CGPath {
        let rr = r(y)
        return ellipse(cx, y, rr, e * rr)
    }

    /// Near half of a section's outline, left to right.
    func frontArc(at y: CGFloat) -> CGPath {
        let rr = r(y)
        let p = CGMutablePath()
        let n = 80
        for i in 0...n {
            let a = CGFloat.pi - CGFloat.pi * CGFloat(i) / CGFloat(n)
            let pt = CGPoint(x: cx + rr * cos(a), y: y + e * rr * sin(a))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

// MARK: - Layout

enum L {
    static let cx: CGFloat = 376          // the cup sits left of centre to balance the handle
    static let tilt: CGFloat = 0.17       // how far we look down onto the rim
    static let rimY: CGFloat = 374
    static let bottomY: CGFloat = 680
    static let rimR: CGFloat = 166
    static let bottomR: CGFloat = 138
    static let fillet: CGFloat = 44
    static let wall: CGFloat = 13
    static let base: CGFloat = 44         // a thick glass base, like a real espresso glass
    static let innerFillet: CGFloat = 38
    static let cremaY: CGFloat = 468      // top of the crema
    static let espressoY: CGFloat = 512   // crema / espresso boundary
    static let raise: CGFloat = -18       // optical centring of the whole glyph
}

func outerCup() -> Cup {
    Cup(cx: L.cx, e: L.tilt, top: L.rimY, bottom: L.bottomY, rTop: L.rimR, rBottom: L.bottomR, fillet: L.fillet)
}

func innerCup() -> Cup {
    outerCup().inset(wall: L.wall, base: L.base, fillet: L.innerFillet)
}

// MARK: - Artwork

/// Draws the field and the glass. `ctx` is in design space and already clipped to the body.
func drawArtwork(_ ctx: CGContext) {
    let px = devicePx(ctx)
    var d = Detail(px: px, bodyPx: D * px)
    drawBackground(ctx)
    if !d.small { drawCrescent(ctx, d) }

    // The cup carries the visual weight and the steam is light, so the group sits a little high.
    ctx.translateBy(x: 0, y: L.raise)
    if d.tiny {
        // At 32 px a larger glyph keeps the cup legible.
        let pivot = CGPoint(x: 412, y: 440)
        ctx.translateBy(x: pivot.x, y: pivot.y)
        ctx.scaleBy(x: 1.1, y: 1.1)
        ctx.translateBy(x: -pivot.x, y: -pivot.y)
        d.px = devicePx(ctx)
    }
    drawGroundShadow(ctx, d)
    drawHandle(ctx, d)
    drawGlass(ctx, d) { drawSteam(ctx, d) }
}

func drawBackground(_ ctx: CGContext) {
    // Indigo at the top settling into deep night blue.
    linear(ctx, gradient([(0, hex(0x2F2C86)), (0.45, hex(0x1B1F62)), (1, hex(0x0A0E31))]),
           CGPoint(x: 250, y: 0), CGPoint(x: 560, y: D))
    // A soft glow behind the glass so the clear walls have something to bend.
    elliptical(ctx, gradient([(0, hex(0x7480F4, 0.32)), (0.55, hex(0x7480F4, 0.12)), (1, hex(0x7480F4, 0))]),
               center: CGPoint(x: L.cx + 24, y: 470), rx: 410, ratio: 0.95)
}

func drawCrescent(_ ctx: CGContext, _ d: Detail) {
    let c = CGPoint(x: 642, y: 168)
    let r: CGFloat = 29
    // moonlight in the sky around it
    elliptical(ctx, gradient([(0, hex(0x9C8CFF, 0.16)), (1, hex(0x9C8CFF, 0))]), center: c, rx: 230, ratio: 1)
    let outsideBite = CGMutablePath()
    outsideBite.addRect(CGRect(x: c.x - 3 * r, y: c.y - 3 * r, width: 6 * r, height: 6 * r))
    outsideBite.addPath(ellipse(c.x + 12, c.y - 9, r * 0.9, r * 0.9))
    with(ctx) {
        ctx.setShadow(offset: .zero, blur: 14 * d.px, color: hex(0xFFE2A8, 0.38))
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        clip(ctx, outsideBite, evenOdd: true)
        fill(ctx, ellipse(c.x, c.y, r, r), hex(0xFFF0CC))
        ctx.endTransparencyLayer()
    }
}

func drawGroundShadow(_ ctx: CGContext, _ d: Detail) {
    let y = outerCup().lowestY
    softFill(ctx, d, ellipse(L.cx + 12, y - 4, 194, 26), sigma: d.tiny ? 4 : 14,
             solid(hex(0x020416, 0.62)), y0: 0, y1: D)
    if !d.small {
        // light passing through glass and coffee leaves a faint warm caustic
        softFill(ctx, d, ellipse(L.cx + 26, y + 1, 86, 7), sigma: 8, solid(hex(0xFFB060, 0.16)), y0: 0, y1: D)
    }
}

func handleCentreline() -> CGPath {
    let cup = outerCup()
    let p = CGMutablePath()
    let y0: CGFloat = 418, y1: CGFloat = 600
    p.move(to: CGPoint(x: L.cx + cup.r(y0) - 16, y: y0))
    p.addCurve(to: CGPoint(x: L.cx + 254, y: 506),
               control1: CGPoint(x: L.cx + 218, y: 398),
               control2: CGPoint(x: L.cx + 254, y: 444))
    p.addCurve(to: CGPoint(x: L.cx + cup.r(y1) - 16, y: y1),
               control1: CGPoint(x: L.cx + 254, y: 566),
               control2: CGPoint(x: L.cx + 208, y: 606))
    return p
}

func drawHandle(_ ctx: CGContext, _ d: Detail) {
    let line = handleCentreline()
    ctx.saveGState()
    defer { ctx.restoreGState() }
    // The centreline starts inside the wall; stopping the handle at the inner wall fuses it like a glass joint
    // instead of showing its round end inside the empty glass.
    let outside = CGMutablePath()
    outside.addRect(CGRect(x: -100, y: -100, width: D + 200, height: D + 200))
    outside.addPath(innerCup().region(from: L.rimY))
    clip(ctx, outside, evenOdd: true)
    if d.tiny {
        ctx.addPath(line)
        ctx.setLineWidth(d.w(36, min: 1.5))
        ctx.setLineCap(.round)
        ctx.setStrokeColor(white(0.62))
        ctx.strokePath()
        return
    }
    let handle = line.copy(strokingWithWidth: d.w(36, min: 2.4), lineCap: .round, lineJoin: .round, miterLimit: 10)
    let box = handle.boundingBoxOfPath
    with(ctx) {
        clip(ctx, handle)
        linear(ctx, gradient([(0, white(0.26)), (0.5, white(0.12)), (1, white(0.18))]),
               CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.maxY))
        if !d.small {
            // glass darkens just inside its bright edge
            fill(ctx, innerBand(handle, 6, 12), hex(0x0A0E35, 0.16))
        }
        clip(ctx, innerBand(handle, 0, d.w(6, min: 0.9)))
        linear(ctx, gradient([(0, white(0.75)), (0.6, white(0.35)), (1, white(0.5))]),
               CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.maxY))
    }
    if !d.small {
        // a specular line along the upper curve of the handle
        with(ctx) {
            clip(ctx, handle)
            ctx.translateBy(x: -2, y: -5)
            softStroke(ctx, d, line, width: 6, sigma: 2.2, white(0.5))
        }
    }
}

/// `behindFront` draws whatever sits inside the glass but behind its front wall (the steam).
func drawGlass(_ ctx: CGContext, _ d: Detail, behindFront: () -> Void) {
    let outer = outerCup()
    let inner = innerCup()
    let silhouette = outer.region(from: L.rimY)
    let cavity = inner.region(from: L.rimY)
    let lowest = outer.lowestY
    let innerLowest = inner.lowestY

    // 1. The glass itself: a faint body; the walls and the base, being thicker, a little brighter.
    with(ctx) {
        clip(ctx, silhouette)
        let a: CGFloat = d.tiny ? 0.4 : 1
        linear(ctx, gradient([(0, white(0.11 * a)), (0.65, white(0.06 * a)), (1, white(0.18))]),
               CGPoint(x: 0, y: L.rimY - 30), CGPoint(x: 0, y: lowest))
    }
    let walls = CGMutablePath()
    walls.addPath(silhouette)
    walls.addPath(cavity)
    fill(ctx, walls, white(0.08), evenOdd: true)

    // 2. The coffee: crema over espresso, seen through the front wall.
    with(ctx) {
        clip(ctx, cavity)
        with(ctx) {
            clip(ctx, inner.region(from: L.cremaY))
            linear(ctx, gradient([(0, hex(0xE2AC60)), (1, hex(0xA8652B))]),
                   CGPoint(x: 0, y: L.cremaY), CGPoint(x: 0, y: L.espressoY + 26))
        }
        with(ctx) {
            clip(ctx, inner.region(from: L.espressoY, front: true))
            linear(ctx, gradient([(0, hex(0x55290F)), (0.45, hex(0x34160A)), (1, hex(0x1A0904))]),
                   CGPoint(x: 0, y: L.espressoY), CGPoint(x: 0, y: innerLowest))
            // thinner coffee at the sides lets warm light through
            let rr = inner.r(L.espressoY)
            linear(ctx, gradient([(0, hex(0x93491A, 0.6)), (0.2, hex(0x93491A, 0)),
                                  (0.8, hex(0x93491A, 0)), (1, hex(0x93491A, 0.5))]),
                   CGPoint(x: L.cx - rr, y: 0), CGPoint(x: L.cx + rr, y: 0))
            // soft crema-to-espresso transition
            if !d.tiny {
                softStroke(ctx, d, inner.frontArc(at: L.espressoY), width: 18, sigma: 6, hex(0xA4622B, 0.7))
            }
        }
        // the crema surface, lit from the upper left
        let rc = inner.r(L.cremaY)
        with(ctx) {
            clip(ctx, inner.disc(at: L.cremaY))
            elliptical(ctx, gradient([(0, hex(0xF8D696)), (0.65, hex(0xE7B66E)), (1, hex(0xC88A44))]),
                       center: CGPoint(x: L.cx - 30, y: L.cremaY - 5), rx: rc * 1.05, ratio: L.tilt)
        }
    }

    // 3. Glass edges: bright just inside the silhouette, with a faint dark line behind the light,
    //    strongest at the upper left.
    let edge = d.w(6, min: 1.0)
    if !d.small {
        with(ctx) {
            clip(ctx, silhouette)
            softStroke(ctx, d, silhouette, width: 34, sigma: 8, white(0.09))
        }
        with(ctx) {
            clip(ctx, silhouette)
            fill(ctx, innerBand(silhouette, edge, edge + 6), hex(0x0A0E35, 0.18))
        }
    }
    with(ctx) {
        clip(ctx, silhouette)
        clip(ctx, innerBand(silhouette, 0, edge))
        linear(ctx, gradient([(0, white(0.95)), (0.5, white(0.36)), (1, white(0.5))]),
               CGPoint(x: L.cx - 170, y: L.rimY - 40), CGPoint(x: L.cx + 170, y: lowest))
    }

    // 4. The thick base: a lens of bright glass under the coffee.
    with(ctx) {
        clip(ctx, silhouette)
        let lensY = (innerLowest + lowest) / 2
        softFill(ctx, d, ellipse(L.cx, lensY + 2, inner.r(L.bottomY - L.base) * 0.9, 10),
                 sigma: d.tiny ? 4 : 6, solid(white(0.30)), y0: 0, y1: D)
        if !d.small {
            softFill(ctx, d, ellipse(L.cx + 10, lensY - 2, inner.r(L.bottomY - L.base) * 0.7, 8),
                     sigma: 7, solid(hex(0xFFB86A, 0.22)), y0: 0, y1: D)
        }
        with(ctx) {
            ctx.clip(to: CGRect(x: 0, y: innerLowest - 34, width: D, height: 200))
            ctx.addPath(cavity)
            ctx.setLineWidth(d.w(4, min: 0.8))
            ctx.setStrokeColor(white(0.45))
            ctx.strokePath()
        }
    }

    // 5. Rim: the lip of the glass as an elliptical ring, the near edge brightest.
    let rimOuter = outer.disc(at: L.rimY)
    let rimInner = inner.disc(at: L.rimY)
    with(ctx) {
        // a little depth inside the mouth of the glass
        clip(ctx, rimInner)
        linear(ctx, gradient([(0, hex(0x070A27, 0.30)), (1, hex(0x070A27, 0.0))]),
               CGPoint(x: 0, y: L.rimY - 28), CGPoint(x: 0, y: L.rimY + 26))
    }
    let ring = CGMutablePath()
    ring.addPath(rimOuter)
    ring.addPath(rimInner)
    func rimHalf(front: Bool) {
        with(ctx) {
            ctx.clip(to: CGRect(x: 0, y: front ? L.rimY : 0, width: D, height: front ? D : L.rimY))
            clip(ctx, ring, evenOdd: true)
            linear(ctx, gradient([(0, white(0.42)), (1, white(0.88))]),
                   CGPoint(x: 0, y: L.rimY - 28), CGPoint(x: 0, y: L.rimY + 28))
        }
    }
    rimHalf(front: false)
    behindFront()
    rimHalf(front: true)
    if !d.small {
        // a glint on the far left of the rim, kept on the glass so its blur does not spill into the sky
        with(ctx) {
            clip(ctx, silhouette)
            let a = CGFloat.pi * 1.13
            let g = CGPoint(x: L.cx + outer.r(L.rimY) * cos(a), y: L.rimY + L.tilt * outer.r(L.rimY) * sin(a))
            softFill(ctx, d, ellipse(g.x + 4, g.y + 1, 15, 5.5), sigma: 3, solid(white(0.9)), y0: 0, y1: D)
        }
    }
    with(ctx) {
        ctx.addPath(outer.frontArc(at: L.rimY))
        ctx.setLineWidth(d.w(3.5, min: 0.9))
        ctx.setLineCap(.round)
        ctx.setStrokeColor(white(0.78))
        ctx.strokePath()
    }

    // 6. Specular streaks on the front of the glass.
    func streak(inset: CGFloat, width: CGFloat, from y0: CGFloat, to y1: CGFloat, left: Bool) -> CGPath {
        var l: [CGPoint] = [], r: [CGPoint] = []
        let n = 40
        for i in 0...n {
            let t = CGFloat(i) / CGFloat(n)
            let y = y0 + (y1 - y0) * t
            let x = left ? L.cx - outer.r(y) + inset : L.cx + outer.r(y) - inset
            let hw = width / 2 * pow(sin(CGFloat.pi * t), 0.45)
            l.append(CGPoint(x: x - hw, y: y))
            r.append(CGPoint(x: x + hw, y: y))
        }
        return polygon(l + r.reversed())
    }
    with(ctx) {
        clip(ctx, silhouette)
        if !d.small {
            softFill(ctx, d, streak(inset: 48, width: 50, from: L.rimY + 30, to: L.bottomY - 30, left: true), sigma: 14,
                     gradient([(0, white(0.16)), (1, white(0.04))]), y0: L.rimY, y1: L.bottomY)
        }
        softFill(ctx, d, streak(inset: 28, width: d.w(16, min: 1.2), from: L.rimY + 28, to: L.bottomY - 38, left: true),
                 sigma: d.small ? 0.3 : 2.2,
                 gradient([(0, white(0.82)), (0.6, white(0.46)), (1, white(0.10))]), y0: L.rimY, y1: L.bottomY)
        if !d.tiny {
            softFill(ctx, d, streak(inset: 18, width: d.w(7, min: 0.9), from: L.rimY + 48, to: L.bottomY - 76, left: false),
                     sigma: d.small ? 0.3 : 1.6,
                     gradient([(0, white(0.45)), (1, white(0.08))]), y0: L.rimY, y1: L.bottomY)
        }
    }
}

// MARK: - Steam

/// A tapering S-shaped ribbon rising from `base`.
func wisp(base: CGPoint, height: CGFloat, width: CGFloat, amp: CGFloat, waves: CGFloat, phase: CGFloat, lean: CGFloat) -> CGPath {
    let n = 180
    var c: [CGPoint] = []
    for i in 0...n {
        let t = CGFloat(i) / CGFloat(n)
        let sway = (sin(phase + 2 * CGFloat.pi * waves * t) - sin(phase)) * (0.3 + 0.7 * t)
        c.append(CGPoint(x: base.x + lean * t + amp * sway, y: base.y - height * t))
    }
    var l: [CGPoint] = [], r: [CGPoint] = []
    for i in 0...n {
        let t = CGFloat(i) / CGFloat(n)
        let a = c[max(0, i - 1)], b = c[min(n, i + 1)]
        var nx = -(b.y - a.y), ny = b.x - a.x
        let len = max(1e-6, (nx * nx + ny * ny).squareRoot())
        nx /= len; ny /= len
        let hw = width / 2 * pow(sin(CGFloat.pi * t), 0.55) * (1 - 0.35 * t)
        l.append(CGPoint(x: c[i].x + nx * hw, y: c[i].y + ny * hw))
        r.append(CGPoint(x: c[i].x - nx * hw, y: c[i].y - ny * hw))
    }
    return polygon(l + r.reversed())
}

func drawSteam(_ ctx: CGContext, _ d: Detail) {
    struct W { let x, y, h, w, amp, waves, phase, lean: CGFloat }
    // At 32 px the two wisps only stay apart if they are pushed further apart and drawn thinner.
    let spread: CGFloat = d.tiny ? 10 : 0
    let wisps = [
        W(x: L.cx - 40 - spread, y: 470, h: 340, w: 60, amp: 24, waves: 0.95, phase: 0.0, lean: -2),
        W(x: L.cx + 44 + spread, y: 474, h: 284, w: 52, amp: 20, waves: 0.9, phase: 0.5, lean: 6),
    ]
    let sigma: CGFloat = d.tiny ? 0.45 / d.px : (d.small ? 3.5 : 5.5)
    let peak: CGFloat = d.tiny ? 0.95 : 0.82
    for w in wisps {
        let width = d.tiny ? 1.5 / d.px : d.w(w.w, min: 2.2)
        let path = wisp(base: CGPoint(x: w.x, y: w.y), height: w.h, width: width,
                        amp: w.amp, waves: w.waves, phase: w.phase, lean: w.lean)
        let top = w.y - w.h
        func at(_ y: CGFloat) -> CGFloat { (w.y - y) / w.h }
        if !d.small {
            // a wide, faint halo makes the steam feel soft rather than drawn; inside the glass it stays faint
            with(ctx) {
                clipToSoftMask(ctx, d, region: path.boundingBoxOfPath.insetBy(dx: -30, dy: -30), sigma: 16) { m in
                    m.addPath(path)
                    m.fillPath()
                }
                linear(ctx, gradient([(0, white(0)), (at(L.rimY + 6), white(0.03)), (at(L.rimY - 40), white(0.12)),
                                      (0.75, white(0.08)), (1, white(0))]),
                       CGPoint(x: 0, y: w.y), CGPoint(x: 0, y: top))
            }
        }
        // Rises out of the crema, strongest above the rim, dissolves at the tip. Between the crema and the rim it
        // stays faint so the glass reads as clear; dropping it there would make the wisps start abruptly at the rim.
        let rising: [(CGFloat, CGColor)] = d.tiny
            ? [(at(L.rimY - 10), white(peak * 0.5))]
            : [(at(L.rimY + 30), white(peak * 0.16)), (at(L.rimY - 6), white(peak * 0.5))]
        softFill(ctx, d, path, sigma: sigma,
                 gradient([(0, white(0))] + rising + [(at(L.rimY - 70), white(peak)), (0.82, white(peak * 0.45)), (1, white(0))]),
                 y0: w.y, y1: top)
    }
}

// MARK: - Icon

/// The macOS 26 icon body on a 1024 canvas.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)

/// A continuous-curvature rounded square (SwiftUI's RoundedRectangle with .continuous corners) with the corner
/// radius of the macOS 26 mask, 214.4 on 824. Each corner is three cubics; the numbers are in units of the radius,
/// measured from the corner along the two edges.
func bodyShape(_ rect: CGRect) -> CGPath {
    let r = rect.width * 214.4 / 824
    let p = CGMutablePath()
    p.move(to: CGPoint(x: rect.minX, y: rect.minY + 1.52866 * r))
    for quarter in 0..<4 {
        // the top-left corner turned about the centre
        let turn = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .rotated(by: CGFloat(quarter) * .pi / 2)
            .translatedBy(x: -rect.midX, y: -rect.midY)
        func pt(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + u * r, y: rect.minY + v * r).applying(turn)
        }
        p.addCurve(to: pt(0.07491, 0.63149), control1: pt(0, 1.08849), control2: pt(0, 0.86841))
        p.addCurve(to: pt(0.63149, 0.07491), control1: pt(0.16906, 0.37282), control2: pt(0.37282, 0.16906))
        p.addCurve(to: pt(1.52866, 0), control1: pt(0.86841, 0), control2: pt(1.08849, 0))
        p.addLine(to: pt(rect.width / r - 1.52866, 0))
    }
    p.closeSubpath()
    return p
}

func renderIcon(_ size: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    // a y-down canvas of 1024 units, then the design space of the body
    let s = CGFloat(size) / 1024
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: s, y: -s)
    clip(ctx, bodyShape(body))
    ctx.translateBy(x: body.minX, y: body.minY)
    drawArtwork(ctx)
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, _ url: URL) {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
        fatalError("cannot create \(url.path)")
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("cannot write \(url.path)") }
}

// MARK: - Main

guard CommandLine.arguments.count == 2, CommandLine.arguments[1].hasSuffix(".iconset") else {
    FileHandle.standardError.write("usage: icon <output directory ending in .iconset>\n".data(using: .utf8)!)
    exit(2)
}
let dir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for (name, size) in [("16x16@2x", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256),
                     ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    writePNG(renderIcon(size), dir.appendingPathComponent("icon_\(name).png"))
}
print("wrote \(dir.path)")
