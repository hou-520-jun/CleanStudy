import XCTest
@testable import CleanStudyCore

final class ContentRecognitionTests: XCTestCase {
    private let recognizer = LocalContentRecognizer()

    func testRecognizesEnglishPassageAndSuggestsAppropriateActions() {
        let text = """
        Structured concurrency in Swift provides a clear lifetime for asynchronous child tasks. \
        Because each child task is scoped to its parent, cancellation propagates automatically \
        and prevents tasks from leaking beyond their intended boundary.
        """
        let result = recognizer.recognize(text, source: .ocrResult)

        XCTAssertEqual(result.primaryKind, .englishPassage)
        XCTAssertFalse(result.isUncertain)
        XCTAssertGreaterThanOrEqual(result.confidence, 0.70)
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .translate })
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .explainVocabulary })
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .summarize })
    }

    func testRecognizesCodeWithoutMisclassifyingEnglishCommentsAsEnglishPassage() {
        let code = """
        // This function fetches the latest study record and validates the state before saving.
        func validateStudyRecord(_ record: StudyRecord) -> Bool {
            let message = "This is a long English string literal inside source code for testing."
            guard !record.title.isEmpty && !message.isEmpty else {
                return false
            }
            return true
        }
        """
        let result = recognizer.recognize(code, source: .clipboard)

        XCTAssertEqual(result.primaryKind, .code)
        XCTAssertFalse(result.detectedKinds.contains(.englishPassage))
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .explainCode })
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .checkCodeIssues })
    }

    func testRecognizesQuestionOrProblem() {
        let problem = """
        已知函数 f(x) = x^2 - 4x + 3，求该函数在区间 [0, 3] 上的最大值与最小值，并说明理由？
        """
        let result = recognizer.recognize(problem, source: .shareExtension)

        XCTAssertTrue(result.detectedKinds.contains(.questionOrProblem))
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .solveStrategy })
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .detailedExplanation })
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .guidedLearning })
    }

    func testBareQuestionMarkDoesNotTriggerQuestionOrProblem() {
        for sample in ["真的吗？", "OK?", "Hello?", "？？？"] {
            let result = recognizer.recognize(sample, source: .manualText)
            XCTAssertNotEqual(result.primaryKind, .questionOrProblem, "Bare question mark sample should not be classified as problem: \(sample)")
            XCTAssertTrue(result.isUncertain, "Short ambiguous sample should be uncertain: \(sample)")
            XCTAssertTrue(result.requiresUserConfirmation)
        }
    }

    func testShortEnglishBrandOrLabelDoesNotTriggerEnglishPassage() {
        for sample in ["iPhone 17 Pro", "CleanStudy V1.6", "API Key"] {
            let result = recognizer.recognize(sample, source: .clipboard)
            XCTAssertNotEqual(result.primaryKind, .englishPassage, "Short label should not be classified as English passage: \(sample)")
        }
    }

    func testRecognizesFormulaAndProfessionalConcept() {
        let text = """
        贝叶斯定理（Bayes Theorem）：P(A|B) = P(B|A) * P(A) / P(B)，其中 ∑ P(A_i) = 1。
        """
        let result = recognizer.recognize(text, source: .ocrResult)

        XCTAssertEqual(result.primaryKind, .formulaOrConcept)
        XCTAssertFalse(result.isUncertain)
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .explainConcept })
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .analyzeFormula })
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .giveExamples })
    }

    func testRecognizesStandaloneURL() {
        let result = recognizer.recognize("https://github.com/hou-520-jun/CleanStudy", source: .shareExtension)

        XCTAssertEqual(result.primaryKind, .url)
        XCTAssertEqual(result.confidenceLevel, .high)
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .analyzeLink })
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .saveLink })
    }

    func testSupportsMultiLabelDetectionForCodeWithQuestion() {
        let mixed = """
        为什么下面这段 Swift 代码会报错 Error: cannot find 'item' in scope？
        ```swift
        func renderList(items: [String]) -> Int {
            return item.count
        }
        ```
        """
        let result = recognizer.recognize(mixed, source: .manualText)

        XCTAssertTrue(result.detectedKinds.contains(.code))
        XCTAssertTrue(result.detectedKinds.contains(.questionOrProblem))
        XCTAssertGreaterThanOrEqual(result.detectedKinds.count, 2)
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .analyzeError })
    }

    func testGeneralChineseTextFallsBackToGeneralText() {
        let text = "今天整理了本周的学习计划，准备先把并发编程和离线翻译的边界条件梳理清楚。"
        let result = recognizer.recognize(text, source: .manualText)

        XCTAssertEqual(result.primaryKind, .generalText)
        XCTAssertFalse(result.isUncertain)
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .summarize })
        XCTAssertTrue(result.suggestedActions.contains { $0.kind == .saveToLibrary })
    }

    func testEmptyOrSymbolOnlyInputReturnsUncertainWithConfirmation() {
        for emptySample in ["   \n\t ", "--- === ***"] {
            let result = recognizer.recognize(emptySample, source: .clipboard)
            XCTAssertEqual(result.primaryKind, .uncertain)
            XCTAssertTrue(result.isUncertain)
            XCTAssertTrue(result.requiresUserConfirmation)
            XCTAssertEqual(result.confidenceLevel, .low)
        }
    }

    func testStudyRecordBridgeAndCodableRoundTrip() throws {
        let record = StudyRecord(
            source: .shareExtension,
            title: "Shared Link",
            segments: [BilingualSegment(original: "https://developer.apple.com/documentation/translation")]
        )
        let result = recognizer.recognize(record: record)
        XCTAssertEqual(result.inputSource, .shareExtension)
        XCTAssertEqual(result.primaryKind, .url)

        let data = try JSONEncoder().encode(result)
        let decoded = try JSONDecoder().decode(ContentRecognitionResult.self, from: data)
        XCTAssertEqual(decoded, result)
    }
}
