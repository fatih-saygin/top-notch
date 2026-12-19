// Draws the app icon and the disk-image background. Used by scripts/make_assets.sh.
//   swift draw.swift icon <size> <out.png>
//   swift draw.swift dmg <width> <height> <scale> <out.png>
import AppKit

func save(_ image: NSImage, _ path: String, pixels: NSSize) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(pixels.width), pixelsHigh: Int(pixels.height),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = image.size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(origin: .zero, size: image.size))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

func pill(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius) }

/// macOS icon: rounded square on the 1024 grid (824 px body), dark gradient, the island on top.
func icon(_ size: CGFloat) -> NSImage {
    NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
        let s = size / 1024
        let body = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
        let shape = pill(body, 185 * s)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 24 * s
        shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
        shadow.set()
        NSColor.black.setFill(); shape.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        NSGradient(colors: [NSColor(calibratedRed: 0.42, green: 0.30, blue: 0.95, alpha: 1),
                            NSColor(calibratedRed: 0.93, green: 0.36, blue: 0.62, alpha: 1)])!
            .draw(in: body, angle: -60)
        // Soft light from the top.
        NSGradient(colors: [NSColor.white.withAlphaComponent(0.22), NSColor.white.withAlphaComponent(0)])!
            .draw(in: NSRect(x: body.minX, y: body.midY, width: body.width, height: body.height / 2), angle: -90)

        // The island: a floating black capsule with artwork, two text lines and an equalizer.
        let island = NSRect(x: 172 * s, y: 560 * s, width: 680 * s, height: 220 * s)
        NSGraphicsContext.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        glow.shadowBlurRadius = 40 * s
        glow.shadowOffset = NSSize(width: 0, height: -16 * s)
        glow.set()
        NSColor.black.setFill()
        pill(island, 110 * s).fill()
        NSGraphicsContext.restoreGraphicsState()

        let art = NSRect(x: 232 * s, y: 600 * s, width: 140 * s, height: 140 * s)
        NSGraphicsContext.saveGraphicsState()
        pill(art, 70 * s).addClip()
        NSGradient(colors: [NSColor.systemOrange, NSColor.systemPink])!.draw(in: art, angle: -90)
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.95).setFill()
        pill(NSRect(x: 402 * s, y: 682 * s, width: 230 * s, height: 30 * s), 15 * s).fill()
        NSColor.white.withAlphaComponent(0.45).setFill()
        pill(NSRect(x: 402 * s, y: 630 * s, width: 150 * s, height: 24 * s), 12 * s).fill()
        NSColor.systemPink.setFill()
        for (i, h) in [60, 110, 80, 130].enumerated() {
            let x = (670 + CGFloat(i) * 34) * s
            pill(NSRect(x: x, y: (670 - CGFloat(h) / 2) * s, width: 20 * s, height: CGFloat(h) * s), 10 * s).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        return true
    }
}

/// Disk image window background: soft gradient, arrow between the app and Applications.
func dmgBackground(_ w: CGFloat, _ h: CGFloat) -> NSImage {
    NSImage(size: NSSize(width: w, height: h), flipped: false) { rect in
        NSGradient(colors: [NSColor(calibratedWhite: 0.98, alpha: 1), NSColor(calibratedRed: 0.93, green: 0.92, blue: 0.99, alpha: 1)])!
            .draw(in: rect, angle: -90)
        let title = NSAttributedString(string: "Top Notch", attributes: [
            .font: NSFont.systemFont(ofSize: 22, weight: .bold),
            .foregroundColor: NSColor(calibratedWhite: 0.15, alpha: 1)])
        title.draw(at: NSPoint(x: (w - title.size().width) / 2, y: h - 58))
        let sub = NSAttributedString(string: "Drag the app into Applications  ·  Uygulamayı Uygulamalar klasörüne sürükle", attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor(calibratedWhite: 0.42, alpha: 1)])
        sub.draw(at: NSPoint(x: (w - sub.size().width) / 2, y: h - 84))

        // Arrow centred between the two icons (icons sit at x = 160 and 480, y = 205 from the top).
        let y = h - 205
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: 255, y: y))
        arrow.line(to: NSPoint(x: 375, y: y))
        arrow.lineWidth = 5
        arrow.lineCapStyle = .round
        NSColor(calibratedRed: 0.42, green: 0.30, blue: 0.95, alpha: 0.8).setStroke()
        arrow.stroke()
        let head = NSBezierPath()
        head.move(to: NSPoint(x: 360, y: y + 16))
        head.line(to: NSPoint(x: 380, y: y))
        head.line(to: NSPoint(x: 360, y: y - 16))
        head.lineWidth = 5
        head.lineCapStyle = .round
        head.lineJoinStyle = .round
        head.stroke()
        return true
    }
}

let args = CommandLine.arguments
switch args[1] {
case "icon":
    let px = CGFloat(Double(args[2])!)
    save(icon(px), args[3], pixels: NSSize(width: px, height: px))
case "dmg":
    let w = CGFloat(Double(args[2])!), h = CGFloat(Double(args[3])!), scale = CGFloat(Double(args[4])!)
    save(dmgBackground(w, h), args[5], pixels: NSSize(width: w * scale, height: h * scale))
default:
    fatalError("unknown mode")
}
