import XCTest
@testable import ProfileKit

final class LastLaunchedTests: XCTestCase {
    private func tempTracker() -> (LastLaunchedTracker, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString)")
        let url = dir.appendingPathComponent("last-launched")
        return (LastLaunchedTracker(fileURL: url), url)
    }

    func testMissingFileReturnsNil() {
        let (tracker, _) = tempTracker()
        XCTAssertNil(tracker.lastLaunchedId())
    }

    func testRoundTrip() throws {
        let (tracker, _) = tempTracker()
        try tracker.record(id: "work")
        XCTAssertEqual(tracker.lastLaunchedId(), "work")
    }

    func testOverwritesPreviousValue() throws {
        let (tracker, _) = tempTracker()
        try tracker.record(id: "alpha")
        try tracker.record(id: "beta")
        XCTAssertEqual(tracker.lastLaunchedId(), "beta")
    }
}
