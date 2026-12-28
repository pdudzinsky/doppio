// Draws the README's pictures from the app's own snapshots: rounded corners, a thin edge and a shadow, so that a
// window stands out from GitHub's light and dark page. Run it with `make readme-images`.
// Usage: readme-images <snapshots folder> <images folder>

import AppKit

/// Snapshots are drawn at two pixels per point.
let scale: CGFloat = 2

struct Picture {
    var snapshot: String
    var name: String
    /// Space around the snapshot, in points: the status view has none of its own.
    var padding: CGFloat = 0
}

let pictures = [
    Picture(snapshot: "header-4-active-limit", name: "status", padding: 14),
    Picture(snapshot: "window-x4-limit-change", name: "time-limit"),
    Picture(snapshot: "window-x9-recovery", name: "recovery-guide"),
]

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("readme-images: \(message)\n".utf8))
    exit(1)
}

func load(_ url: URL) -> CGImage {
    guard let data = try? Data(contentsOf: url), let image = NSBitmapImageRep(data: data)?.cgImage else {
        fail("cannot read \(url.path); run make snapshots first")
    }
    return image
}

func framed(_ image: CGImage, padding: CGFloat, dark: Bool) -> Data {
    let margin = 24 * scale
    let inset = padding * scale
    let card = CGRect(x: margin, y: margin, width: CGFloat(image.width) + 2 * inset,
                      height: CGFloat(image.height) + 2 * inset)
    guard let context = CGContext(data: nil, width: Int(card.width + 2 * margin), height: Int(card.height + 2 * margin),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
          let corner = image.cropping(to: CGRect(x: 0, y: 0, width: 1, height: 1)) else { fail("no drawing context") }
    let shape = CGPath(roundedRect: card, cornerWidth: 14 * scale, cornerHeight: 14 * scale, transform: nil)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -6 * scale), blur: 18 * scale,
                      color: CGColor(gray: 0, alpha: dark ? 0.6 : 0.22))
    context.addPath(shape)
    context.setFillColor(CGColor(gray: dark ? 0 : 1, alpha: 1))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(shape)
    context.clip()
    // The padding takes the snapshot's own background: its corner pixel over the whole card.
    context.draw(corner, in: card)
    context.draw(image, in: card.insetBy(dx: inset, dy: inset))
    context.restoreGState()

    context.addPath(shape)
    context.setStrokeColor(CGColor(gray: dark ? 1 : 0, alpha: dark ? 0.2 : 0.14))
    context.setLineWidth(1)
    context.strokePath()

    guard let result = context.makeImage(),
          let data = NSBitmapImageRep(cgImage: result).representation(using: .png, properties: [:]) else {
        fail("cannot encode a picture")
    }
    return data
}

guard CommandLine.arguments.count == 3 else { fail("usage: readme-images <snapshots folder> <images folder>") }
let snapshots = URL(fileURLWithPath: CommandLine.arguments[1])
let images = URL(fileURLWithPath: CommandLine.arguments[2])

for language in ["en", "pl"] {
    let folder = images.appendingPathComponent(language)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for picture in pictures {
        for dark in [false, true] {
            // The status view's snapshots end in -light and -dark, a window's in nothing and -dark.
            let light = picture.snapshot.hasPrefix("header-") ? "-light" : ""
            let file = picture.snapshot + (dark ? "-dark" : light) + ".png"
            let source = snapshots.appendingPathComponent("\(language)/\(file)")
            let target = folder.appendingPathComponent("\(picture.name)-\(dark ? "dark" : "light").png")
            try framed(load(source), padding: picture.padding, dark: dark).write(to: target)
        }
    }
}

// The app's icon, 256 pixels wide.
guard let icon = NSImage(contentsOfFile: "Resources/AppIcon.icns"),
      let small = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 256, pixelsHigh: 256, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0) else { fail("cannot read Resources/AppIcon.icns") }
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: small)
icon.draw(in: NSRect(x: 0, y: 0, width: 256, height: 256))
guard let data = small.representation(using: .png, properties: [:]) else { fail("cannot encode the icon") }
try data.write(to: images.appendingPathComponent("icon.png"))
print("Drew \(pictures.count * 4 + 1) pictures in \(images.path)")
