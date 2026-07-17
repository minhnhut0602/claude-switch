import XCTest
import AppKit
@testable import ProfileKit

final class ColorParsingTests: XCTestCase {
    func testParsesHashHex() throws {
        let c = try NSColor(hexString: "#3B82F6")
        let rgb = c.usingColorSpace(.sRGB)!
        XCTAssertEqual(Double(rgb.redComponent),   0x3B/255.0, accuracy: 0.01)
        XCTAssertEqual(Double(rgb.greenComponent), 0x82/255.0, accuracy: 0.01)
        XCTAssertEqual(Double(rgb.blueComponent),  0xF6/255.0, accuracy: 0.01)
    }

    func testParsesBareHex() throws {
        _ = try NSColor(hexString: "10B981")
    }

    func testInvalidThrows() {
        XCTAssertThrowsError(try NSColor(hexString: "xyz"))
        XCTAssertThrowsError(try NSColor(hexString: "#12345"))
    }
}
