import XCTest
import AppKit
@testable import ProfileKit

final class IconTinterTests: XCTestCase {
    // A tiny solid-blue base image standing in for electron.icns.
    private func fakeBaseIcon() -> NSImage {
        let img = NSImage(size: NSSize(width: 512, height: 512))
        img.lockFocus()
        NSColor.blue.setFill()
        NSRect(x: 0, y: 0, width: 512, height: 512).fill()
        img.unlockFocus()
        return img
    }

    func testRenderProducesExactPixelSize() throws {
        let tinter = IconTinter()
        let rep = try tinter.render(base: fakeBaseIcon(),
                                    color: try NSColor(hexString: "#3B82F6"),
                                    letter: "W",
                                    pixels: 256)
        XCTAssertEqual(rep.pixelsWide, 256)
        XCTAssertEqual(rep.pixelsHigh, 256)
    }

    func testWriteICNSProducesNonEmptyFile() throws {
        let tinter = IconTinter()
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString).icns")
        try tinter.writeICNS(base: fakeBaseIcon(),
                             color: try NSColor(hexString: "#10B981"),
                             letter: "B",
                             to: out)
        let size = try FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int ?? 0
        XCTAssertGreaterThan(size, 0)
    }

    func testRenderBadgeProducesExactPixelSize() throws {
        let tinter = IconTinter()
        let rep = try tinter.renderBadge(
            color: try NSColor(hexString: "#3B82F6"), letter: "W", pixels: 22)
        XCTAssertEqual(rep.pixelsWide, 22)
        XCTAssertEqual(rep.pixelsHigh, 22)
    }

    func testRenderBadgeAt44px() throws {
        let tinter = IconTinter()
        let rep = try tinter.renderBadge(
            color: try NSColor(hexString: "#10B981"), letter: "A", pixels: 44)
        XCTAssertEqual(rep.pixelsWide, 44)
        XCTAssertEqual(rep.pixelsHigh, 44)
    }
}
