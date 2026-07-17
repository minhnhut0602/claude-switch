import AppKit
import Foundation

public struct IconTinter {
    public init() {}

    /// Render a single badged bitmap at the given pixel size.
    public func render(base: NSImage, color: NSColor, letter: String, pixels: Int) throws -> NSBitmapImageRep {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
            throw IconTinterError.baseIconLoadFailed
        }
        rep.size = NSSize(width: pixels, height: pixels)

        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx

        let full = NSRect(x: 0, y: 0, width: pixels, height: pixels)
        base.draw(in: full, from: .zero, operation: .copy, fraction: 1.0)

        // Badge: circle in bottom-right, diameter 40% of icon.
        let d = CGFloat(pixels) * 0.4
        let inset = CGFloat(pixels) * 0.04
        let badgeRect = NSRect(x: full.maxX - d - inset, y: inset, width: d, height: d)
        color.setFill()
        NSBezierPath(ovalIn: badgeRect).fill()

        // Letter, only when large enough to read.
        if pixels >= 32, let ch = letter.first {
            let fontSize = d * 0.6
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: fontSize),
                .foregroundColor: NSColor.white,
            ]
            let str = NSString(string: String(ch).uppercased())
            let textSize = str.size(withAttributes: attrs)
            let origin = NSPoint(
                x: badgeRect.midX - textSize.width / 2,
                y: badgeRect.midY - textSize.height / 2)
            str.draw(at: origin, withAttributes: attrs)
        }

        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    /// Standard icon sizes as (base points, scale) — Apple iconset layout.
    private static let variants: [(points: Int, scale: Int)] = [
        (16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)
    ]

    /// Render a standalone colored badge (circle with white letter) at the given pixel size.
    /// Used for menu-bar status item icons. Letter always drawn (unlike corner badge).
    public func renderBadge(color: NSColor, letter: String, pixels: Int) throws -> NSBitmapImageRep {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
            throw IconTinterError.baseIconLoadFailed
        }
        rep.size = NSSize(width: pixels, height: pixels)

        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx

        let full = NSRect(x: 0, y: 0, width: pixels, height: pixels)
        // Circle centered, 85% of canvas
        let margin = CGFloat(pixels) * 0.075
        let circleRect = full.insetBy(dx: margin, dy: margin)
        color.setFill()
        NSBezierPath(ovalIn: circleRect).fill()

        // Letter centered
        let fontSize = circleRect.width * 0.55
        if let ch = letter.first {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: fontSize),
                .foregroundColor: NSColor.white,
            ]
            let str = NSString(string: String(ch).uppercased())
            let textSize = str.size(withAttributes: attrs)
            let origin = NSPoint(
                x: circleRect.midX - textSize.width / 2,
                y: circleRect.midY - textSize.height / 2)
            str.draw(at: origin, withAttributes: attrs)
        }

        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    /// Render all sizes, assemble a .icns via iconutil, write to `dest`.
    public func writeICNS(base: NSImage, color: NSColor, letter: String, to dest: URL) throws {
        let fm = FileManager.default
        let iconset = fm.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString).iconset")
        try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: iconset) }

        for v in Self.variants {
            let pixels = v.points * v.scale
            let rep = try render(base: base, color: color, letter: letter, pixels: pixels)
            guard let png = rep.representation(using: .png, properties: [:]) else {
                throw IconTinterError.baseIconLoadFailed
            }
            let suffix = v.scale == 2 ? "@2x" : ""
            let name = "icon_\(v.points)x\(v.points)\(suffix).png"
            try png.write(to: iconset.appendingPathComponent(name))
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
        proc.arguments = ["-c", "icns", iconset.path, "-o", dest.path]
        try proc.run()
        proc.waitUntilExit()
        if proc.terminationStatus != 0 {
            throw IconTinterError.iconutilFailed(proc.terminationStatus)
        }
    }
}
