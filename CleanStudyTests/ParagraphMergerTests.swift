import XCTest
@testable import CleanStudyCore

final class ParagraphMergerTests: XCTestCase {
    func testMergesCloseLinesIntoSingleParagraphAndSplitsDistantParagraphs() {
        let blocks = [
            OCRBlock(
                text: "Second paragraph starts here.",
                boundingBox: NormalizedRect(x: 0.1, y: 0.45, width: 0.8, height: 0.03),
                confidence: 0.99
            ),
            OCRBlock(
                text: "First line of intro-",
                boundingBox: NormalizedRect(x: 0.1, y: 0.80, width: 0.75, height: 0.03),
                confidence: 0.99
            ),
            OCRBlock(
                text: "duction continues here.",
                boundingBox: NormalizedRect(x: 0.1, y: 0.76, width: 0.75, height: 0.03),
                confidence: 0.99
            )
        ]

        let paragraphs = ParagraphMerger.merge(blocks: blocks)
        XCTAssertEqual(paragraphs.count, 2)
        XCTAssertEqual(paragraphs[0], "First line of introduction continues here.")
        XCTAssertEqual(paragraphs[1], "Second paragraph starts here.")
    }

    func testEmptyBlocksReturnsEmptyArray() {
        let paragraphs = ParagraphMerger.merge(blocks: [
            OCRBlock(text: "   ", boundingBox: NormalizedRect(x: 0, y: 0.5, width: 0.2, height: 0.02), confidence: 0.8)
        ])
        XCTAssertTrue(paragraphs.isEmpty)
    }
}
