import XCTest
@testable import ProfileKit

final class ProfileTests: XCTestCase {
    func testCodableRoundTrip() throws {
        let p = Profile(id: "work", name: "Work", color: "#3B82F6",
                        dataDir: "~/.claude-switch/data/work",
                        appPath: "~/Applications/Claude - Work.app")
        let data = try JSONEncoder().encode(p)
        let decoded = try JSONDecoder().decode(Profile.self, from: data)
        XCTAssertEqual(decoded, p)
    }

    func testSlugifyLowercasesAndDashes() {
        XCTAssertEqual(Profile.slugify("My Work Account"), "my-work-account")
    }

    func testSlugifyReturnsEmptyForAllPunctuation() {
        XCTAssertEqual(Profile.slugify("!!!"), "")
    }
}
