import XCTest
@testable import CleanStudyCore

final class AIAssistantTests: XCTestCase {
    func testLocalTextAnalyzerExtractsSentencesAndContentWords() {
        let record = StudyRecord(
            source: .sample,
            title: "On-device Learning",
            segments: [
                BilingualSegment(
                    original: "On-device translation keeps personal notes private and removes API costs.",
                    translated: "端侧翻译可以保护个人笔记隐私并免除 API 费用。"
                )
            ]
        )

        let analyzer = LocalTextAnalyzer()
        let report = analyzer.formatLocalReport(for: record)
        XCTAssertTrue(report.contains("本地词句结构分析（非 AI 对话）"))
        XCTAssertTrue(report.contains("1 段、1 句"))

        let vocab = analyzer.extractVocabulary(from: record.fullOriginalText)
        let extractedWords = Set(vocab.map { $0.word.lowercased() })
        XCTAssertTrue(extractedWords.contains("translation"))
        XCTAssertTrue(extractedWords.contains("personal"))
        XCTAssertTrue(extractedWords.contains("private"))
        XCTAssertFalse(extractedWords.contains("and"))

        let prompt = PromptBuilder.buildStudyPrompt(record: record, question: "请解释 private 的用法")
        XCTAssertTrue(prompt.contains("On-device translation"))
        XCTAssertTrue(prompt.contains("请解释 private 的用法"))
    }

    func testLocalTextAnalyzerFiltersLongFunctionWords() {
        let analyzer = LocalTextAnalyzer()
        let text = "Although there should have been something between them, privacy remains essential."
        let vocab = analyzer.extractVocabulary(from: text)
        let extractedWords = Set(vocab.map { $0.word.lowercased() })

        XCTAssertTrue(extractedWords.contains("privacy"))
        XCTAssertTrue(extractedWords.contains("essential"))
        XCTAssertFalse(extractedWords.contains("although"))
        XCTAssertFalse(extractedWords.contains("should"))
        XCTAssertFalse(extractedWords.contains("something"))
        XCTAssertFalse(extractedWords.contains("between"))
    }

    func testOpenAIConfigURLNormalization() {
        let config = AIProviderConfig(enabled: true, baseURLString: "http://192.168.1.100:11434/v1/", model: "qwen2.5:7b")
        XCTAssertEqual(config.chatCompletionsURL?.absoluteString, "http://192.168.1.100:11434/v1/chat/completions")
    }
}
