import SwiftUI
import UIKit
import CleanStudyCore

public struct AIQuestionSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var questionInput: String = ""
    @State private var localAnalysisReport: String?
    @State private var showContextEditor: Bool = false
    @State private var goalDraft: String = ""
    @State private var summaryDraft: String = ""
    @State private var showBackfillSheet: Bool = false
    @State private var backfillSource: String = "千问"
    @State private var backfillText: String = ""

    private let externalAISources = ["千问", "豆包", "元宝", "ChatGPT", "Gemini", "其他 AI"]

    public init() {}

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let record = appState.currentRecord {
                    modeBanner
                    taskContextBar(record: record)
                    quickActionStrip(record: record)

                    if appState.aiConfig.enabled {
                        aiChatBody(record: record)
                        inputBar(record: record)
                    } else {
                        promptAndBackfillBody(record: record)
                        inputBar(record: record)
                    }
                } else {
                    ContentUnavailableView("暂无内容", systemImage: "text.bubble")
                }
            }
            .navigationTitle(appState.aiConfig.enabled ? "AI 任务协作" : "上下文协作与外部 AI")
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
                            let packet = PromptBuilder.buildPortableContextPacket(record: record, question: q)
                            appState.copyToClipboard(packet, label: "便携上下文包")
                        } label: {
                            Label("复制上下文包", systemImage: "doc.on.doc")
                        }
                    }
                }
            }
            .sheet(isPresented: $showBackfillSheet) {
                backfillSheet
            }
        }
    }

    private var modeBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: appState.aiConfig.enabled ? "network" : "arrow.triangle.2.circlepath")
                .font(.caption)
                .foregroundStyle(Color.accentColor)
            Text(appState.aiConfig.enabled
                 ? "接口模式：\(appState.aiConfig.model)（自动同步任务目标与已确认结论）"
                 : "零费用外部 AI 协作模式：导出上下文包 → 任意 AI 提问 → 回填沉淀")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground))
    }

    private func taskContextBar(record: StudyRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                if !showContextEditor {
                    goalDraft = record.taskGoal
                    summaryDraft = record.confirmedSummary
                }
                withAnimation(.easeInOut(duration: 0.2)) {
                    showContextEditor.toggle()
                }
            } label: {
                HStack {
                    Label("任务上下文（目标与已确认结论）", systemImage: "scope")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    if !record.taskGoal.isEmpty || !record.confirmedSummary.isEmpty {
                        Text("已设置")
                            .font(.caption2)
                            .foregroundStyle(Color.accentColor)
                    }
                    Image(systemName: showContextEditor ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            if showContextEditor {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("当前任务目标（例如：理清这段并发代码的设计取舍）", text: $goalDraft)
                        .font(.footnote)
                        .padding(8)
                        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 8))

                    TextField("用户已确认的结论/进度（仅存你核实过的内容）", text: $summaryDraft, axis: .vertical)
                        .lineLimit(2...4)
                        .font(.footnote)
                        .padding(8)
                        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 8))

                    HStack {
                        Spacer()
                        Button("保存任务上下文") {
                            appState.updateTaskContext(goal: goalDraft, confirmedSummary: summaryDraft)
                            showContextEditor = false
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.06))
    }

    private func quickActionStrip(record: StudyRecord) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AIQuickAction.allCases) { action in
                    Button {
                        if appState.aiConfig.enabled {
                            Task { await appState.askAI(question: action.promptText) }
                        } else {
                            let packet = PromptBuilder.buildPortableContextPacket(record: record, question: action.promptText)
                            appState.copyToClipboard(packet, label: "「\(action.title)」上下文包")
                        }
                    } label: {
                        Text(appState.aiConfig.enabled ? action.title : "复制「\(action.title)」上下文")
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
                            Text("针对当前任务随时提问")
                                .font(.headline)
                            Text("将携带原始事实、任务目标、已确认结论与最近上下文请求你配置的接口；AI 回答默认标注「待核实」，可由你确认采纳。")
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

    private func promptAndBackfillBody(record: StudyRecord) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Label("方式一：导出便携上下文包给外部 AI", systemImage: "arrow.up.forward.app")
                        .font(.subheadline.weight(.semibold))
                    Text("自动打包「原始事实 + 任务目标 + 已确认结论 + 历史回答」，粘贴到千问 / 豆包 / 元宝 / ChatGPT / Gemini，换平台也不丢上下文。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    let defaultPacket = PromptBuilder.buildPortableContextPacket(
                        record: record,
                        question: questionInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? AIQuickAction.explain.promptText
                            : questionInput
                    )
                    HStack(spacing: 8) {
                        ShareLink(item: defaultPacket) {
                            Label("系统分享上下文", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        }

                        Button {
                            backfillText = UIPasteboard.general.string ?? ""
                            showBackfillSheet = true
                        } label: {
                            Label("回填外部回答", systemImage: "tray.and.arrow.down")
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
                .padding(14)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                if !record.qaMessages.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("已记录的任务交流（可跨 AI 沉淀与确认）", systemImage: "bubble.left.and.bubble.right")
                            .font(.subheadline.weight(.semibold))
                        ForEach(record.qaMessages) { message in
                            messageBubble(message)
                        }
                    }
                }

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
                        Text("使用 Apple NaturalLanguage 在端侧进行分句与英文实词提取，不联网、不冒充 AI 问答。")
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
                if message.role == .assistant {
                    HStack(spacing: 6) {
                        if let source = message.sourceLabel, !source.isEmpty {
                            Text(source)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.14), in: Capsule())
                        }
                        Text(message.trustLevel.displayLabel)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(message.trustLevel == .userConfirmed ? .green : .orange)
                        Spacer()
                    }
                }

                Text(message.content)
                    .font(.body)
                    .textSelection(.enabled)
                    .foregroundStyle(message.role == .user ? .white : .primary)

                if message.role == .assistant {
                    HStack(spacing: 12) {
                        Button {
                            appState.toggleMessageConfirmation(messageID: message.id)
                        } label: {
                            Label(
                                message.trustLevel == .userConfirmed ? "已确认" : "确认采纳",
                                systemImage: message.trustLevel == .userConfirmed ? "checkmark.seal.fill" : "checkmark.seal"
                            )
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(message.trustLevel == .userConfirmed ? .green : .secondary)
                        }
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
                    ? "输入你的问题（将携带任务目标与已确认结论）"
                    : "输入问题以生成完整上下文包（点击右侧复制）",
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
                    let packet = PromptBuilder.buildPortableContextPacket(record: record, question: q)
                    appState.copyToClipboard(packet, label: "带问题的上下文包")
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

    private var backfillSheet: some View {
        NavigationStack {
            Form {
                Section("回答来源（用于跨 AI 溯源）") {
                    Picker("来源 AI", selection: $backfillSource) {
                        ForEach(externalAISources, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("粘贴外部 AI 的回答内容") {
                    TextEditor(text: $backfillText)
                        .frame(minHeight: 160)
                    Button("从剪贴板读取") {
                        backfillText = UIPasteboard.general.string ?? ""
                    }
                }
            }
            .navigationTitle("回填外部 AI 回答")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showBackfillSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存回任务") {
                        appState.importExternalAIReply(backfillText, sourceLabel: backfillSource)
                        backfillText = ""
                        showBackfillSheet = false
                    }
                    .disabled(backfillText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
