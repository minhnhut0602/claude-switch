// Draws the icon for release builds, so they do not ship Claude's own icon.
// Usage: swift make-icon.swift <out.icns>
import AppKit

let out = CommandLine.arguments[1]
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(pixels)
    NSColor(srgbRed: 0.12, green: 0.16, blue: 0.23, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 0.1 * s, y: 0.1 * s, width: 0.8 * s, height: 0.8 * s),
                 xRadius: 0.18 * s, yRadius: 0.18 * s).fill()
    // Two overlapping profiles.
    let d = 0.36 * s
    NSColor(srgbRed: 0.06, green: 0.73, blue: 0.51, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 0.22 * s, y: 0.38 * s, width: d, height: d)).fill()
    NSColor(srgbRed: 0.23, green: 0.51, blue: 0.96, alpha: 0.9).setFill()
    NSBezierPath(ovalIn: NSRect(x: 0.42 * s, y: 0.26 * s, width: d, height: d)).fill()
    return rep.representation(using: .png, properties: [:])!
}

for points in [16, 32, 128, 256, 512] {
    try draw(points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try draw(points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", out]
try p.run()
p.waitUntilExit()
if p.terminationStatus != 0 { fatalError("iconutil failed") }
