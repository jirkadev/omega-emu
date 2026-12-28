import XCTest
@testable import EmulatorKit

final class SevenZipTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: scratch) }

    private var fixture: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/sample.7z")
    }

    func testExtractsWantedFilesFlattened() throws {
        let urls = try SevenZip.extract(from: fixture, extensions: ["md", "sms", "gg"], to: scratch)
        XCTAssertEqual(Set(urls.map(\.lastPathComponent)), ["a.md", "b.SMS", "d.gg"])  // no c.txt, no dotfile
        let b = try Data(contentsOf: scratch.appending(path: "b.SMS"))
        XCTAssertEqual(b.count, 5001)
        XCTAssertEqual(try Data(contentsOf: scratch.appending(path: "a.md")).count, 3000)
    }

    func testLeavesExistingFilesAlone() throws {
        try Data("mine".utf8).write(to: scratch.appending(path: "a.md"))
        let urls = try SevenZip.extract(from: fixture, extensions: ["md"], to: scratch)
        XCTAssertTrue(urls.isEmpty)
        XCTAssertEqual(try String(contentsOf: scratch.appending(path: "a.md"), encoding: .utf8), "mine")
    }

    func testRejectsNonArchive() throws {
        let junk = scratch.appending(path: "junk.7z")
        try Data(repeating: 7, count: 500).write(to: junk)
        XCTAssertThrowsError(try SevenZip.extract(from: junk, extensions: ["md"], to: scratch))
        XCTAssertThrowsError(try SevenZip.extract(from: scratch.appending(path: "missing.7z"), extensions: ["md"], to: scratch))
    }
}
