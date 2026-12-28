import SwiftUI
import PhotosUI
import CleanStudyCore

public struct StudyWorkspaceView: View {
    @Environment(AppState.self) private var appState
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showManualInputSheet: Bool = false
    @State private var manualInputText: String = ""

    public init() {}

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                quickCaptureBar

                if let error = appState.errorMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.primary)
                        Spacer()
                        Button("关闭") {
                            appState.errorMessage = nil
                        }
                        .font(.footnote.weight(.medium))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.orange.opacity(0.12))
                }

                if appState.isProcessing {
                    ProgressView(appState.statusMessage ?? "正在处理...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let record = appState.currentRecord {
                    recordContentView(record)
                } else {
                    emptyStateView
                }
            }
            .navigationTitle("CleanStudy 净学")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let record = appState.currentRecord {
                        Button {
                            appState.togglePin(id: record.id)
                        } label: {
                            Image(systemName: record.isPinned ? "pin.fill" : "pin")
                        }
                    }
                }
            }
            .sheet(isPresented: Binding(
                get: { appState.showAISheet },
                set: { appState.showAISheet = $0 }
            )) {
                AIQuestionSheet()
            }
            .sheet(isPresented: $showManualInputSheet) {
                manualInputSheet
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        await appState.processImageData(data, source: .photoLibrary)
                    }
                    selectedPhotoItem = nil
                }
            }
        }
    }

    private var quickCaptureBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label("相册截图", systemImage: "photo")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                }

                Button {
                    Task { await appState.importFromClipboard() }
                } label: {
                    Label("剪贴板", systemImage: "doc.on.clipboard")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(.secondarySystemBackground), in: Capsule())
                }

                Button {
                    manualInputText = ""
                    showManualInputSheet = true
                } label: {
                    Label("输入英文", systemImage: "text.cursor")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(.secondarySystemBackground), in: Capsule())
                }

                Button {
                    Task { await appState.loadSampleStudyCard() }
                } label: {
                    Label("示例", systemImage: "sparkles")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(.secondarySystemBackground), in: Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Color(.systemBackground))
    }

    private func recordContentView(_ record: StudyRecord) -> some View {
        VStack(spacing: 0) {
            HStack {
                Label(record.source.displayName, systemImage: record.source.systemImage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("·")
                    .foregroundStyle(.secondary)
                Text(record.translationEngineLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("显示模式", selection: Binding(
                    get: { appState.displayMode },
                    set: { appState.updateDisplayMode($0) }
                )) {
                    ForEach(DisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 190)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(Array(record.segments.enumerated()), id: \.element.id) { index, segment in
                        segmentCard(index: index, segment: segment)
                    }
                }
                .padding(16)
            }

            bottomActionBar(record)
        }
    }

    private func segmentCard(index: Int, segment: BilingualSegment) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("段落 \(index + 1)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    let text: String
                    switch appState.displayMode {
                    case .bilingual:
                        text = segment.translated.isEmpty ? segment.original : "\(segment.original)\n\(segment.translated)"
                    case .translatedOnly:
                        text = segment.translated.isEmpty ? segment.original : segment.translated
                    case .originalOnly:
                        text = segment.original
                    }
                    appState.copyToClipboard(text, label: "段落")
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if appState.displayMode != .translatedOnly {
                Text(segment.original)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if appState.displayMode == .bilingual && !segment.translated.isEmpty {
                Divider()
            }

            if appState.displayMode != .originalOnly {
                if segment.translated.isEmpty {
                    Text("等待翻译...")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text(segment.translated)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private func bottomActionBar(_ record: StudyRecord) -> some View {
        HStack(spacing: 10) {
            Button {
                appState.copyToClipboard(record.bilingualMarkdown, label: "双语对照")
            } label: {
                Label("复制对照", systemImage: "doc.on.doc")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            }

            ShareLink(item: record.bilingualMarkdown) {
                Label("分享", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            }

            Button {
                appState.showAISheet = true
            } label: {
                Label(appState.aiConfig.enabled ? "问 AI" : "AI / Prompt", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var emptyStateView: some View {
        ContentUnavailableView {
            Label("随时抓取屏幕英文", systemImage: "text.viewfinder")
        } description: {
            Text("使用「相册截图」「剪贴板」，或在「配置」中绑定 iPhone 动作按钮 / 轻点背面一键截屏翻译。")
        } actions: {
            Button("加载示例卡片") {
                Task { await appState.loadSampleStudyCard() }
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var manualInputSheet: some View {
        NavigationStack {
            VStack(spacing: 12) {
                TextEditor(text: $manualInputText)
                    .padding(8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    .padding()
            }
            .navigationTitle("输入或粘贴英文")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showManualInputSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("开始翻译") {
                        let text = manualInputText
                        showManualInputSheet = false
                        Task { await appState.processPlainText(text, source: .manualText) }
                    }
                    .disabled(manualInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
