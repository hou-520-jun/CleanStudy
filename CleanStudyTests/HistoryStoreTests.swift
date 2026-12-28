import XCTest
@testable import CleanStudyCore

final class HistoryStoreTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanStudyHistoryTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testUpsertSearchPinAndDelete() throws {
        let store = HistoryStore(baseDirectory: tempDir)
        let r1 = StudyRecord(
            source: .shortcutScreenshot,
            title: "Swift Concurrency",
            segments: [BilingualSegment(original: "Actors protect mutable state.", translated: "Actor 保护可变状态。")]
        )
        let r2 = StudyRecord(
            source: .clipboard,
            title: "Vision OCR",
            segments: [BilingualSegment(original: "Vision recognizes text on device.", translated: "Vision 在端侧识别文字。")]
        )

        try store.upsert(r1)
        try store.upsert(r2)

        let loaded = store.load()
        XCTAssertEqual(loaded.count, 2)

        let pinned = try store.togglePin(id: r1.id)
        XCTAssertEqual(pinned.first?.id, r1.id)
        XCTAssertTrue(pinned.first?.isPinned == true)

        let hits = store.search(records: pinned, query: "端侧")
        XCTAssertEqual(hits.count, 1)
        XCTAssertEqual(hits.first?.id, r2.id)

        let afterDelete = try store.delete(id: r2.id)
        XCTAssertEqual(afterDelete.count, 1)
    }
}
