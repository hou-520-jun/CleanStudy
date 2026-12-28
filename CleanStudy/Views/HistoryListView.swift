import SwiftUI
import CleanStudyCore

public struct HistoryListView: View {
    @Environment(AppState.self) private var appState
    @State private var showClearConfirm: Bool = false

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState
        NavigationStack {
            Group {
                if appState.records.isEmpty {
                    ContentUnavailableView(
                        "暂无学习记录",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("你识别和翻译过的英文内容会自动保存在这里。")
                    )
                } else {
                    List {
                        let pinned = appState.filteredRecords.filter(\.isPinned)
                        let recent = appState.filteredRecords.filter { !$0.isPinned }

                        if !pinned.isEmpty {
                            Section("已置顶") {
                                ForEach(pinned) { record in
                                    recordRow(record)
                                }
                            }
                        }

                        Section(pinned.isEmpty ? "最近记录" : "其他记录") {
                            ForEach(recent) { record in
                                recordRow(record)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("最近记录")
            .searchable(text: $bindableState.searchQuery, prompt: "搜索原文、译文或 AI 问答")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !appState.records.isEmpty {
                        Button("清空", role: .destructive) {
                            showClearConfirm = true
                        }
                    }
                }
            }
            .confirmationDialog("确定清空所有学习记录吗？", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("清空全部", role: .destructive) {
                    appState.clearAllHistory()
                }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private func recordRow(_ record: StudyRecord) -> some View {
        Button {
            appState.selectRecord(record)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(record.source.displayName, systemImage: record.source.systemImage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if record.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.accentColor)
                    }
                    Spacer()
                    Text(record.updatedAt, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Text(record.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                if let firstTrans = record.segments.first?.translated, !firstTrans.isEmpty {
                    Text(firstTrans)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                if !record.qaMessages.isEmpty {
                    Text("含 \(record.qaMessages.count) 条 AI 问答")
                        .font(.caption2)
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.vertical, 4)
        }
        .swipeActions(edge: .leading) {
            Button {
                appState.togglePin(id: record.id)
            } label: {
                Label(record.isPinned ? "取消置顶" : "置顶", systemImage: record.isPinned ? "pin.slash" : "pin")
            }
            .tint(.orange)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                appState.deleteRecord(id: record.id)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }
}
