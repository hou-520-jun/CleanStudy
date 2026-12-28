import SwiftUI
import CleanStudyCore

public struct SettingsAndGuideView: View {
    @Environment(AppState.self) private var appState

    @State private var aiEnabled: Bool = false
    @State private var aiBaseURL: String = ""
    @State private var aiModel: String = ""
    @State private var aiAPIKey: String = ""
    @State private var didLoadFields: Bool = false

    public init() {}

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    guideRow(
                        step: "1",
                        title: "建立 2 步快捷指令（最推荐的一键截屏）",
                        detail: "打开 iPhone「快捷指令」App → 新建快捷指令 → 添加「截屏」→ 添加「CleanStudy：识别并翻译屏幕截图」，并将输入设为「截屏」。"
                    )
                    guideRow(
                        step: "2",
                        title: "绑定动作按钮或轻点背面",
                        detail: "iPhone 15 Pro 及更新机型：设置 → 动作按钮 → 快捷指令；其他机型：设置 → 辅助功能 → 触控 → 轻点背面（轻点两下/三下）→ 选择该快捷指令。"
                    )
                    guideRow(
                        step: "3",
                        title: "跨应用系统分享（Share Sheet）",
                        detail: "在 Safari、相册、微信或 PDF 中选中文字或图片 → 点系统「分享」→ 选择「发送到 CleanStudy」，即可自动导入并翻译。"
                    )
                } header: {
                    Text("iPhone 跨应用一键调用指南")
                } footer: {
                    Text("受 iOS 沙盒限制，第三方 App 无法静默后台截屏；通过「快捷指令 + 动作按钮/轻点背面」可实现任意 App 内一键直达。")
                }

                Section {
                    Picker("翻译引擎", selection: Binding(
                        get: { appState.translationEngine },
                        set: { appState.updateTranslationEngine($0) }
                    )) {
                        ForEach(TranslationEngineKind.allCases) { engine in
                            Text(engine.title).tag(engine)
                        }
                    }

                    Toggle("翻译完成后自动复制双语对照", isOn: Binding(
                        get: { appState.autoCopyTranslation },
                        set: { appState.updateAutoCopy($0) }
                    ))

                    if appState.currentRecord != nil {
                        Button("使用当前引擎重新翻译") {
                            Task { await appState.retranslateCurrentRecord() }
                        }
                    }
                } header: {
                    Text("翻译设置（优先免费离线）")
                } footer: {
                    Text("默认使用 Apple Vision OCR + Apple 系统离线翻译（iOS 18+ 真机零费用）。首次使用时系统会提示下载英文/中文离线语言包。")
                }

                Section {
                    Toggle("启用自定义 OpenAI 兼容 AI 接口", isOn: $aiEnabled)
                    if aiEnabled {
                        TextField("接口地址 (Base URL)", text: $aiBaseURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)

                        TextField("模型名称 (Model)", text: $aiModel)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        SecureField("API Key（本地 Ollama 可留空，仅存 Keychain）", text: $aiAPIKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    Button("保存 AI 配置") {
                        let config = AIProviderConfig(
                            enabled: aiEnabled,
                            baseURLString: aiBaseURL,
                            model: aiModel
                        )
                        appState.saveAIConfig(config, apiKey: aiAPIKey)
                    }
                } header: {
                    Text("AI 提问设置")
                } footer: {
                    Text("未开启自定义接口时，App 不进行伪造的“离线 AI 对话”，而是提供「一键生成完整提问 Prompt 复制/转发」与「本地词句结构提取」。如需在 App 内直接 AI 对话，可配置局域网 Ollama（填写电脑局域网 IP，iPhone 上 localhost 指向手机自身）或 OpenAI 兼容接口；API Key 仅保存在设备 Keychain。")
                }
            }
            .navigationTitle("配置与使用指南")
            .onAppear {
                if !didLoadFields {
                    aiEnabled = appState.aiConfig.enabled
                    aiBaseURL = appState.aiConfig.baseURLString
                    aiModel = appState.aiConfig.model
                    aiAPIKey = appState.loadStoredAPIKey()
                    didLoadFields = true
                }
            }
        }
    }

    private func guideRow(step: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(step)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.accentColor, in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
