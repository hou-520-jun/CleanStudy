import XCTest
@testable import CleanStudyCore

final class AppGroupInboxTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanStudyInboxTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testSaveAndConsumeImageCapture() throws {
        let inbox = AppGroupInbox(baseDirectory: tempDir)
        let sampleBytes = Data([0xFF, 0xD8, 0xFF, 0xE0])

        let saved = try inbox.saveImageCapture(sampleBytes, source: .shareExtension)
        XCTAssertEqual(saved.kind, .image)
        XCTAssertNotNil(saved.imageFilename)

        let consumed = inbox.consumePendingCapture()
        XCTAssertEqual(consumed?.id, saved.id)
        XCTAssertNil(inbox.consumePendingCapture())

        if let filename = consumed?.imageFilename {
            let loaded = inbox.loadImageData(filename: filename, deleteAfterRead: true)
            XCTAssertEqual(loaded, sampleBytes)
            XCTAssertNil(inbox.loadImageData(filename: filename, deleteAfterRead: true))
        } else {
            XCTFail("Expected image filename")
        }
    }

    func testSaveAndConsumeTextCapture() throws {
        let inbox = AppGroupInbox(baseDirectory: tempDir)
        try inbox.saveTextCapture("Hello CleanStudy", source: .shortcutScreenshot)

        let consumed = inbox.consumePendingCapture()
        XCTAssertEqual(consumed?.kind, .text)
        XCTAssertEqual(consumed?.text, "Hello CleanStudy")
    }

    func testSaveAndConsumeClipboardRequest() throws {
        let inbox = AppGroupInbox(baseDirectory: tempDir)
        try inbox.saveClipboardRequest(source: .clipboard)

        let consumed = inbox.consumePendingCapture()
        XCTAssertEqual(consumed?.kind, .clipboard)
        XCTAssertEqual(consumed?.source, .clipboard)
    }
}
