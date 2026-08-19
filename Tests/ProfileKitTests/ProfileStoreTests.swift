import XCTest
@testable import ProfileKit

final class ProfileStoreTests: XCTestCase {
    private func tempStore() throws -> (ProfileStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("profiles.json")
        return (ProfileStore(fileURL: url), url)
    }

    func testEmptyWhenFileMissing() throws {
        let (store, _) = try tempStore()
        XCTAssertEqual(try store.load(), [])
    }

    func testAddPersistsAndLoads() throws {
        let (store, _) = try tempStore()
        let p = Profile(id: "work", name: "Work", color: "#3B82F6",
                        dataDir: "d", appPath: "a")
        try store.add(p)
        XCTAssertEqual(try store.load(), [p])
    }

    func testAddDuplicateIdThrows() throws {
        let (store, _) = try tempStore()
        let p = Profile(id: "work", name: "Work", color: "#3B82F6", dataDir: "d", appPath: "a")
        try store.add(p)
        XCTAssertThrowsError(try store.add(p))
    }

    func testRemoveById() throws {
        let (store, _) = try tempStore()
        let p = Profile(id: "work", name: "Work", color: "#3B82F6", dataDir: "d", appPath: "a")
        try store.add(p)
        try store.remove(id: "work")
        XCTAssertEqual(try store.load(), [])
    }

    func testUpdateReplacesProfileById() throws {
        let (store, _) = try tempStore()
        let p = Profile(id: "work", name: "Work", color: "#3B82F6", dataDir: "d", appPath: "a")
        try store.add(p)
        var updated = p
        updated.color = "#000000"
        try store.update(updated)
        XCTAssertEqual(try store.load(), [updated])
    }

    func testUpdateThrowsNotFound() throws {
        let (store, _) = try tempStore()
        let p = Profile(id: "work", name: "Work", color: "#3B82F6", dataDir: "d", appPath: "a")
        XCTAssertThrowsError(try store.update(p))
    }
}
