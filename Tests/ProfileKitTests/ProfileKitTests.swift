import XCTest
@testable import ProfileKit

final class ProfileKitTests: XCTestCase {
    func testVersion() {
        XCTAssertEqual(ProfileKit.version, "0.1.0")
    }
}
