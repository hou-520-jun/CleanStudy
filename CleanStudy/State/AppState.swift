import Foundation
import Observation
import SwiftUI
import UIKit
import CleanStudyCore
#if canImport(Translation)
import Translation
#endif

@MainActor
@Observable
public final class AppState {
    public static weak var active: AppState?

    public enum Tab: Hashable {
        case study
        case history
        case settings
    }

    public var selectedTab: Tab = .study
    public var records: [StudyRecord] = []
    public var currentRecord: StudyRecord?
    public var displayMode: DisplayMode = .bilingual
    public var translationEngine: TranslationEngineKind = .appleOnDevice
    public var aiConfig: AIProviderConfig = AIProviderConfig()
    public var autoCopyTranslation: Bool = false

    public var isProcessing: Bool = false
    public var statusMessage: String?
    public var errorMessage: String?
    public var toastMessage: String?
    public var isAskingAI: Bool = false
    public var showAISheet: Bool = false
    public var searchQuery: String = ""

    #if canImport(Translation)
    public var translationConfiguration: TranslationSession.Configuration?
    private var pendingTranslationRecordID: UUID?
    #endif

    private let ocrService: OCRServiceProtocol
    private let historyStore: HistoryStore
    private let inbox: AppGroupInbox
    private let settingsStore: SettingsStore
    private let keychainStore: KeychainStore

    public init(
        ocrService: OCRServiceProtocol = VisionOCRService(),
        historyStore: HistoryStore = HistoryStore(),
        inbox: AppGroupInbox = AppGroupInbox(),
        settingsStore: SettingsStore = SettingsStore(),
        keychainStore: KeychainStore = KeychainStore()
    ) {
        self.ocrService = ocrService
        self.historyStore = historyStore
        self.inbox = inbox
        self.settingsStore = settingsStore
        self.keychainStore = keychainStore

        self.records = historyStore.load()
        self.currentRecord = self.records.first
        self.displayMode = settingsStore.displayMode
        self.translationEngine = settingsStore.translationEngine
        self.aiConfig = settingsStore.aiProviderConfig
        self.autoCopyTranslation = settingsStore.autoCopyTranslation

        AppState.active = self
    }

    public var filteredRecords: [StudyRecord] {
        historyStore.search(records: records, query: searchQuery)
    }

    public func consumePendingInboxIfNeeded() async {
        guard let payload = inbox.consumePendingCapture() else { return }
        selectedTab = .study
        switch payload.kind {
        case .image:
            if let filename = payload.imageFilename,
               let data = inbox.loadImageData(filename: filename, deleteAfterRead: true) {
                await processImageData(data, source: payload.source)
            }
        case .text:
            if let text = payload.text {
                await processPlainText(text, source: payload.source)
            }
        case .clipboard:
            await importFromClipboard()
        }
    }

    public func handleIncomingURL(_ url: URL) async {
        guard url.scheme?.lowercased() == AppGroupConfig.urlScheme else { return }
        await consumePendingInboxIfNeeded()
    }

    public func importFromClipboard() async {
        if let image = UIPasteboard.general.image,
           let data = image.jpegData(compressionQuality: 0.92) {
            await processImageData(data, source: .clipboard)
            return
        }
        if let text = UIPasteboard.general.string,
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            await processPlainText(text, source: .clipboard)
            return
        }
        errorMessage = "剪贴板中没有检测到图片或文本。"
    }

    public func loadSampleStudyCard() async {
        let sampleText = """
        Large language models can run directly on edge devices, enabling private, zero-cost study workflows without sending personal notes to external servers.

        By combining on-device OCR with local translation, learners can capture any English article or app interface and immediately review bilingual explanations.
        """
        await processPlainText(sampleText, source: .sample)
    }

    public func processImageData(_ data: Data, source: CaptureSource) async {
        isProcessing = true
        errorMessage = nil
        statusMessage = "正在识别图片中的文字..."
        defer {
            isProcessing = false
            statusMessage = nil
        }

        do {
            let blocks = try await ocrService.recognizeTextBlocks(from: data)
            let paragraphs = ParagraphMerger.merge(blocks: blocks)
            guard !paragraphs.isEmpty else {
                errorMessage = OCRError.noTextDetected.localizedDescription
                return
            }
            await createRecordAndTranslate(paragraphs: paragraphs, source: source)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func processPlainText(_ rawText: String, source: CaptureSource) async {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "输入内容为空。"
            return
        }

        isProcessing = true
        errorMessage = nil
        statusMessage = "正在整理段落并翻译..."
        defer {
            isProcessing = false
            statusMessage = nil
        }

        let normalized = trimmed
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let paragraphs = normalized
            .components(separatedBy: "\n\n")
            .map { $0.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        await createRecordAndTranslate(paragraphs: paragraphs.isEmpty ? [trimmed] : paragraphs, source: source)
    }

    private func createRecordAndTranslate(paragraphs: [String], source: CaptureSource) async {
        let segments = paragraphs.map { BilingualSegment(original: $0, translated: "") }
        let record = StudyRecord(
            source: source,
            title: StudyRecord.makeTitle(from: paragraphs.first ?? ""),
            segments: segments,
            translationEngineLabel: translationEngine.title
        )

        saveRecord(record)
        await translate(record: record)
    }

    public func retranslateCurrentRecord() async {
        guard let currentRecord else { return }
        await translate(record: currentRecord)
    }

    private func translate(record: StudyRecord) async {
        let paragraphs = record.segments.map(\.original)
        guard !paragraphs.isEmpty else { return }

        switch translationEngine {
        case .appleOnDevice:
            #if canImport(Translation)
            let availability = await AppleOnDeviceTranslationService.checkAvailability(
                source: Locale.Language(identifier: "en"),
                target: Locale.Language(identifier: "zh-Hans")
            )
            switch availability {
            case .installed, .needsDownload:
                // Drive both installed translation and system download prompts via SwiftUI .translationTask(configuration).
                pendingTranslationRecordID = record.id
                translationConfiguration = TranslationSession.Configuration(
                    source: Locale.Language(identifier: "en"),
                    target: Locale.Language(identifier: "zh-Hans")
                )
            case .unsupported:
                // Graceful fallback (e.g. Simulator) while informing user clearly.
                let fallback = (try? await OfflineFallbackTranslationService().translateParagraphs(paragraphs)) ?? paragraphs
                applyTranslations(fallback, to: record.id, engineLabel: "离线占位模式")
                errorMessage = TranslationServiceError.unsupportedOnDevice.localizedDescription
            }
            #else
            let fallback = (try? await OfflineFallbackTranslationService().translateParagraphs(paragraphs)) ?? paragraphs
            applyTranslations(fallback, to: record.id, engineLabel: "离线占位模式")
            #endif

        case .openAICompatible:
            do {
                let service = OpenAICompatibleTranslationService(
                    config: aiConfig,
                    apiKey: keychainStore.loadAPIKey()
                )
                let translated = try await service.translateParagraphs(paragraphs)
                applyTranslations(translated, to: record.id, engineLabel: "自定义 AI 翻译")
            } catch {
                errorMessage = error.localizedDescription
            }

        case .offlineFallback:
            let fallback = (try? await OfflineFallbackTranslationService().translateParagraphs(paragraphs)) ?? paragraphs
            applyTranslations(fallback, to: record.id, engineLabel: "仅原文 / 离线占位")
        }
    }

    #if canImport(Translation)
    @available(iOS 18.0, *)
    public func performAppleTranslation(using session: TranslationSession) async {
        guard let targetID = pendingTranslationRecordID ?? currentRecord?.id,
              let record = records.first(where: { $0.id == targetID }) else {
            translationConfiguration = nil
            pendingTranslationRecordID = nil
            return
        }

        do {
            try await session.prepareTranslation()
            var outputs: [String] = []
            for segment in record.segments {
                let response = try await session.translate(segment.original)
                outputs.append(response.targetText)
            }
            applyTranslations(outputs, to: record.id, engineLabel: "Apple 离线翻译")
        } catch {
            errorMessage = "系统离线翻译失败：\(error.localizedDescription)"
        }
        translationConfiguration = nil
        pendingTranslationRecordID = nil
    }
    #endif

    private func applyTranslations(_ translations: [String], to recordID: UUID, engineLabel: String) {
        guard var record = records.first(where: { $0.id == recordID }) else { return }
        for idx in record.segments.indices {
            if idx < translations.count {
                record.segments[idx].translated = translations[idx]
            }
        }
        record.translationEngineLabel = engineLabel
        record.updatedAt = Date()
        saveRecord(record)

        if autoCopyTranslation {
            UIPasteboard.general.string = record.bilingualMarkdown
            showToast("已自动复制双语对照")
        }
    }

    public func askAI(question: String) async {
        guard aiConfig.enabled else {
            errorMessage = "未启用自定义大模型接口，请点击「复制 Prompt」转发给外部 AI，或先在「配置」中接入 OpenAI 兼容接口。"
            return
        }
        guard let record = currentRecord else { return }
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let userMsg = QAMessage(role: .user, content: trimmed)
        do {
            records = try historyStore.appendMessage(userMsg, to: record.id)
            if let updated = records.first(where: { $0.id == record.id }) {
                currentRecord = updated
            }
        } catch {
            errorMessage = "保存提问失败：\(error.localizedDescription)"
            return
        }

        let latestForPrompt = currentRecord ?? record
        isAskingAI = true
        errorMessage = nil
        defer { isAskingAI = false }

        do {
            let assistant = OpenAICompatibleAIAssistant(
                config: aiConfig,
                apiKey: keychainStore.loadAPIKey()
            )
            let reply = try await assistant.answer(question: trimmed, record: latestForPrompt)
            let assistantMsg = QAMessage(
                role: .assistant,
                content: reply,
                trustLevel: .aiGenerated,
                sourceLabel: "接口: \(aiConfig.model)"
            )
            records = try historyStore.appendMessage(assistantMsg, to: record.id)
            if let updated = records.first(where: { $0.id == record.id }) {
                currentRecord = updated
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func updateTaskContext(goal: String, confirmedSummary: String) {
        guard let record = currentRecord else { return }
        let trimmedGoal = goal.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSummary = confirmedSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            records = try historyStore.updateTaskContext(
                recordID: record.id,
                goal: trimmedGoal,
                confirmedSummary: trimmedSummary
            )
            if let updated = records.first(where: { $0.id == record.id }) {
                currentRecord = updated
            }
            showToast("已更新任务目标与已确认结论")
        } catch {
            errorMessage = "更新任务上下文失败：\(error.localizedDescription)"
        }
    }

    public func importExternalAIReply(_ replyText: String, sourceLabel: String) {
        guard let record = currentRecord else { return }
        let trimmed = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "回填的外部 AI 回答为空。"
            return
        }
        let cleanSource = sourceLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSource = cleanSource.isEmpty ? "外部 AI" : cleanSource
        let replyMsg = QAMessage(
            role: .assistant,
            content: trimmed,
            trustLevel: .aiGenerated,
            sourceLabel: resolvedSource
        )
        do {
            records = try historyStore.appendMessage(replyMsg, to: record.id)
            if let updated = records.first(where: { $0.id == record.id }) {
                currentRecord = updated
            }
            showToast("已回填 \(resolvedSource) 的回答")
        } catch {
            errorMessage = "保存回填回答失败：\(error.localizedDescription)"
        }
    }

    public func toggleMessageConfirmation(messageID: UUID) {
        guard let record = currentRecord,
              let target = record.qaMessages.first(where: { $0.id == messageID }),
              target.role == .assistant else { return }
        let nextLevel: KnowledgeTrustLevel = target.trustLevel == .userConfirmed ? .aiGenerated : .userConfirmed
        do {
            records = try historyStore.updateMessageTrustLevel(
                recordID: record.id,
                messageID: messageID,
                trustLevel: nextLevel
            )
            currentRecord = records.first(where: { $0.id == record.id })
            showToast(nextLevel == .userConfirmed ? "已标记为「用户已确认」" : "已恢复为「待核实」")
        } catch {
            errorMessage = "更新可信状态失败：\(error.localizedDescription)"
        }
    }

    public func runLocalTextAnalysis(for record: StudyRecord) -> String {
        LocalTextAnalyzer().formatLocalReport(for: record)
    }

    public func selectRecord(_ record: StudyRecord) {
        currentRecord = record
        selectedTab = .study
    }

    public func deleteRecord(id: UUID) {
        do {
            records = try historyStore.delete(id: id)
            if currentRecord?.id == id {
                currentRecord = records.first
            }
        } catch {
            errorMessage = "删除记录失败：\(error.localizedDescription)"
        }
    }

    public func togglePin(id: UUID) {
        do {
            records = try historyStore.togglePin(id: id)
            if let updated = records.first(where: { $0.id == id }) {
                if currentRecord?.id == id {
                    currentRecord = updated
                }
            }
        } catch {
            errorMessage = "置顶操作失败：\(error.localizedDescription)"
        }
    }

    public func clearAllHistory() {
        do {
            try historyStore.clearAll()
            records = []
            currentRecord = nil
            showToast("已清空最近记录")
        } catch {
            errorMessage = "清空失败：\(error.localizedDescription)"
        }
    }

    public func updateDisplayMode(_ mode: DisplayMode) {
        displayMode = mode
        settingsStore.displayMode = mode
    }

    public func updateTranslationEngine(_ engine: TranslationEngineKind) {
        translationEngine = engine
        settingsStore.translationEngine = engine
    }

    public func updateAutoCopy(_ enabled: Bool) {
        autoCopyTranslation = enabled
        settingsStore.autoCopyTranslation = enabled
    }

    public func saveAIConfig(_ config: AIProviderConfig, apiKey: String) {
        aiConfig = config
        settingsStore.aiProviderConfig = config
        keychainStore.saveAPIKey(apiKey)
        showToast("配置已安全保存")
    }

    public func loadStoredAPIKey() -> String {
        keychainStore.loadAPIKey() ?? ""
    }

    public func copyToClipboard(_ text: String, label: String = "内容") {
        UIPasteboard.general.string = text
        showToast("已复制\(label)")
    }

    public func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(for: .seconds(2))
            if toastMessage == message {
                toastMessage = nil
            }
        }
    }

    private func saveRecord(_ record: StudyRecord) {
        do {
            records = try historyStore.upsert(record)
            currentRecord = record
        } catch {
            errorMessage = "保存学习记录失败：\(error.localizedDescription)"
        }
    }
}
