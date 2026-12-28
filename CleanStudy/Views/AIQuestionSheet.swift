import SwiftUI
import CleanStudyCore

public struct AIQuestionSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var questionInput: String = ""
    @State private var localAnalysisReport: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let record = appState.currentRecord {
                    modeBanner

                    quickActionStrip(record: record)

                    if appState.aiConfig.enabled {
                        aiChatBody(record: record)
                        inputBar(record: record)
                    } else {
                        promptAndLocalToolsBody(record: record)
                        inputBar(record: record)
                    }
                } else {
                    ContentUnavailableView("暂无内容", systemImage: "text.bubble")
                }
            }
            .navigationTitle(appState.aiConfig.enabled ? "AI 学习提问" : "AI Prompt 与词句工具")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let record = appState.currentRecord {
                        Button {
                            let q = questionInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? AIQuickAction.explain.promptText
                                : questionInput
                            let prompt = PromptBuilder.buildStudyPrompt(record: record, question: q)
                            appState.copyToClipboard(prompt, label: "完整提问 Prompt")
                        } label: {
                            Label("复制 Prompt", systemImage: "doc.on.doc")
                        }
                    }
                }
            }
        }
    }

    private var modeBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: appState.aiConfig.enabled ? "network" : "doc.on.doc")
                .font(.caption)
                .foregroundStyle(Color.accentColor)
            Text(appState.aiConfig.enabled
                 ? "已接入自定义 AI 接口：\(appState.aiConfig.model)"
                 : "未配置大模型接口 · 当前提供「一键复制 Prompt」与「本地词句提取（非 AI）」")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground))
    }

    private func quickActionStrip(record: StudyRecord) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AIQuickAction.allCases) { action in
                    Button {
                        if appState.aiConfig.enabled {
                            Task { await appState.askAI(question: action.promptText) }
                        } else {
                            let prompt = PromptBuilder.buildStudyPrompt(record: record, question: action.promptText)
                            appState.copyToClipboard(prompt, label: "「\(action.title)」Prompt")
                        }
                    } label: {
                        Text(appState.aiConfig.enabled ? action.title : "复制「\(action.title)」Prompt")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                    }
                    .disabled(appState.isAskingAI)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private func aiChatBody(record: StudyRecord) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if record.qaMessages.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.title2)
                                .foregroundStyle(Color.accentColor)
                            Text("针对当前内容随时提问")
                                .font(.headline)
                            Text("将携带本页原文、译文与最近对话上下文，请求你配置的 OpenAI 兼容接口。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 32)
                        .padding(.horizontal, 20)
                    } else {
                        ForEach(record.qaMessages) { message in
                            messageBubble(message)
                                .id(message.id)
                        }
                    }

                    if appState.isAskingAI {
                        HStack {
                            ProgressView()
                            Text("正在请求模型...")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(16)
            }
            .onChange(of: record.qaMessages.count) { _, _ in
                if let lastID = record.qaMessages.last?.id {
                    withAnimation {
                        proxy.scrollTo(lastID, anchor: .bottom)
                    }
                }
            }
        }
    }

    private func promptAndLocalToolsBody(record: StudyRecord) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Label("方式一：零费用转发到外部 AI", systemImage: "arrow.up.forward.app")
                        .font(.subheadline.weight(.semibold))
                    Text("点击上方快捷动作或下方输入框，会自动把「英文原文 + 中文译文 + 你的问题」拼装成完整 Prompt 并复制，可直接粘贴到 ChatGPT / DeepSeek / 豆包等常用 App。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    let defaultPrompt = PromptBuilder.buildStudyPrompt(
                        record: record,
                        question: questionInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? AIQuickAction.explain.promptText
                            : questionInput
                    )
                    ShareLink(item: defaultPrompt) {
                        Label("通过系统分享转发 Prompt", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(14)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("方式二：本地词句结构提取（非 AI）", systemImage: "text.magnifyingglass")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Button(localAnalysisReport == nil ? "生成提取结果" : "刷新") {
                            localAnalysisReport = appState.runLocalTextAnalysis(for: record)
                        }
                        .font(.caption.weight(.medium))
                    }

                    if let report = localAnalysisReport {
                        Text(report)
                            .font(.footnote)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text("使用 Apple NaturalLanguage 在端侧进行分句与英文实词词性标注，不联网、不冒充 AI 问答。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(14)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(16)
        }
    }

    private func messageBubble(_ message: QAMessage) -> some View {
        HStack {
            if message.role == .user { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 6) {
                Text(message.content)
                    .font(.body)
                    .textSelection(.enabled)
                    .foregroundStyle(message.role == .user ? .white : .primary)

                if message.role == .assistant {
                    HStack {
                        Spacer()
                        Button {
                            appState.copyToClipboard(message.content, label: "AI 回答")
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(12)
            .background(
                message.role == .user ? Color.accentColor : Color(.secondarySystemBackground),
                in: RoundedRectangle(cornerRadius: 14)
            )
            if message.role == .assistant { Spacer(minLength: 24) }
        }
    }

    private func inputBar(record: StudyRecord) -> some View {
        HStack(spacing: 10) {
            TextField(
                appState.aiConfig.enabled
                    ? "输入你的问题（如：这句话的语法重点是什么？）"
                    : "输入问题以生成完整 Prompt（点击右侧复制）",
                text: $questionInput,
                axis: .vertical
            )
            .lineLimit(1...4)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))

            Button {
                let q = questionInput
                if appState.aiConfig.enabled {
                    questionInput = ""
                    Task { await appState.askAI(question: q) }
                } else {
                    let prompt = PromptBuilder.buildStudyPrompt(record: record, question: q)
                    appState.copyToClipboard(prompt, label: "带问题的 Prompt")
                }
            } label: {
                Image(systemName: appState.aiConfig.enabled ? "arrow.up.circle.fill" : "doc.on.doc.fill")
                    .font(.title2)
            }
            .disabled(questionInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || appState.isAskingAI)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}
