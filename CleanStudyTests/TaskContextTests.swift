import XCTest
@testable import CleanStudyCore

final class TaskContextTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanStudyTaskContextTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testLegacyV1StudyRecordJSONDecodesWithSafeDefaults() throws {
        let legacyJSON = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "createdAt": "2026-12-28T10:00:00Z",
          "updatedAt": "2026-12-28T10:05:00Z",
          "source": "clipboard",
          "title": "Legacy V1 Record",
          "segments": [
            {
              "id": "22222222-2222-2222-2222-222222222222",
              "original": "Actors isolate mutable state.",
              "translated": "Actor 隔离可变状态。"
            }
          ],
          "qaMessages": [
            {
              "id": "33333333-3333-3333-3333-333333333333",
              "role": "assistant",
              "content": "Legacy AI reply",
              "createdAt": "2026-12-28T10:06:00Z"
            }
          ],
          "isPinned": true,
          "translationEngineLabel": "Apple 离线翻译"
        }
        """.data(using: .utf8)!

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(StudyRecord.self, from: legacyJSON)

        XCTAssertEqual(decoded.taskGoal, "")
        XCTAssertEqual(decoded.confirmedSummary, "")
        XCTAssertEqual(decoded.qaMessages.count, 1)
        XCTAssertEqual(decoded.qaMessages.first?.trustLevel, .aiGenerated)
        XCTAssertNil(decoded.qaMessages.first?.sourceLabel)
    }

    func testPortableContextPacketSeparatesFactsConfirmedAndUnverifiedAI() {
        let confirmedMsg = QAMessage(
            role: .assistant,
            content: "Actor 通过串行执行器防止数据竞争。",
            trustLevel: .userConfirmed,
            sourceLabel: "豆包"
        )
        let unverifiedMsg = QAMessage(
            role: .assistant,
            content: "或许还可以改用全局锁替代 Actor。",
            trustLevel: .aiGenerated,
            sourceLabel: "千问"
        )

        let record = StudyRecord(
            source: .shareExtension,
            title: "Swift Concurrency",
            segments: [
                BilingualSegment(original: "Actors protect mutable state.", translated: "Actor 保护可变状态。")
            ],
            qaMessages: [confirmedMsg, unverifiedMsg],
            taskGoal: "弄清 Actor 与传统锁的适用边界",
            confirmedSummary: "已确认 Actor 用于异步状态隔离"
        )

        let packet = PromptBuilder.buildPortableContextPacket(
            record: record,
            question: "请对比一下两者的性能开销",
            targetLabel: "ChatGPT"
        )

        XCTAssertTrue(packet.contains("【原始事实（不可篡改基准）】"))
        XCTAssertTrue(packet.contains("Actors protect mutable state."))
        XCTAssertTrue(packet.contains("【当前任务目标】\n弄清 Actor 与传统锁的适用边界"))
        XCTAssertTrue(packet.contains("【用户已确认的结论与进度】\n已确认 Actor 用于异步状态隔离"))
        XCTAssertTrue(packet.contains("[豆包 | 用户已确认] Actor 通过串行执行器防止数据竞争。"))
        XCTAssertTrue(packet.contains("[千问 | AI生成·待核实] 或许还可以改用全局锁替代 Actor。"))
        XCTAssertTrue(packet.contains("【本次问题】\n请对比一下两者的性能开销"))
    }

    func testHistoryStoreAppendMessageAndUpdateTrustLevel() throws {
        let store = HistoryStore(baseDirectory: tempDir)
        let record = StudyRecord(
            source: .manualText,
            title: "Task Context Persistence",
            segments: [BilingualSegment(original: "Keep context portable.", translated: "保持上下文可移植。")],
            taskGoal: "验证多 AI 回填与确认状态持久化"
        )
        try store.upsert(record)

        let externalReply = QAMessage(
            role: .assistant,
            content: "来自外部 AI 的解释",
            trustLevel: .aiGenerated,
            sourceLabel: "千问"
        )
        try store.appendMessage(externalReply, to: record.id)

        var loaded = store.load()
        XCTAssertEqual(loaded.first?.qaMessages.count, 1)
        XCTAssertEqual(loaded.first?.qaMessages.first?.trustLevel, .aiGenerated)
        XCTAssertEqual(loaded.first?.qaMessages.first?.sourceLabel, "千问")

        try store.updateMessageTrustLevel(
            recordID: record.id,
            messageID: externalReply.id,
            trustLevel: .userConfirmed
        )
        loaded = store.load()
        XCTAssertEqual(loaded.first?.confirmedMessages.count, 1)
        XCTAssertEqual(loaded.first?.unverifiedAIMessages.count, 0)
    }
}
