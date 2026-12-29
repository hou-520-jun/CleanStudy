# CleanStudy（净学）

[![iOS Build & Test](https://github.com/hou-520-jun/CleanStudy/actions/workflows/ios-build.yml/badge.svg)](https://github.com/hou-520-jun/CleanStudy/actions/workflows/ios-build.yml)

**CleanStudy（净学）** 是一个面向 **iOS 18+ 及老机型** 的轻量端侧学习工具：以 **Apple Vision 端侧 OCR + 系统离线翻译 + 可选自定义 AI 接口** 为核心，不绑定特定系统级 AI，帮助用户在阅读英文内容时快速完成文字识别、段落重组、双语对照与学习记录管理。

---

## 项目现状与事实边界

本项目仍处于早期迭代阶段。以下严格区分「代码已实现」「云端 CI 已验证」「尚待真机验证」与「未来规划」：

### 1. 已实现（代码层面）

- **端侧 OCR 与段落重组（`CleanStudyCore`）**
  - `VisionOCRService`：基于 Apple `Vision`（`VNRecognizeTextRequest` `.accurate` 模式、语言校正、`en-US` / `zh-Hans`）识别图片文字，处理 `UIImage.Orientation` 方向映射。
  - `ParagraphMerger`：按 Vision 归一化坐标进行同行合并、垂直行距聚类与跨行连字符（`-`）拼接。
- **双模式翻译架构（`CleanStudyCore` + `CleanStudy`）**
  - Apple `Translation` 框架接入：通过 `LanguageAvailability` 检查语言包状态，并由 SwiftUI `.translationTask` 触发系统离线翻译与语言包下载提示。
  - `OpenAICompatibleTranslationService`：可选的自定义 OpenAI 兼容翻译接口（支持用户自行配置 Base URL、Model 与 API Key）。
  - `OfflineFallbackTranslationService`：在不支持系统离线翻译的环境（如 iOS 模拟器）下保留原文并给出明确提示。
- **学习辅助与 AI 提问（诚实区分本地分析与大模型）**
  - `LocalTextAnalyzer`：**本地词句结构提取工具（非生成式 AI）**，基于 `NaturalLanguage`（`NLTokenizer` / `NLTagger`）进行分句、实词词性标注（无词性资产时降级为闭类虚词过滤），不冒充生成式 AI 对话。
  - `PromptBuilder`：一键拼装包含英文原文、中文译文与用户问题的完整提问 Prompt，支持复制或系统分享到外部 AI 应用。
  - `OpenAICompatibleAIAssistant`：当用户主动开启自定义 OpenAI 兼容接口（如局域网 Ollama 或自有端点）时，支持携带最近 8 轮 `qaMessages` 上下文进行多轮问答；API Key 仅保存在 iOS Keychain（`KeychainStore`）。
- **跨应用入口与本地记录**
  - `CleanStudyShareExtension`（`ShareViewController`）：接收系统分享菜单传入的图片或文本，写入 App Group 收件箱（`AppGroupInbox`）并尝试通过 `cleanstudy://inbox` 深链唤醒主 App。
  - `CleanStudyIntents`：提供 3 个基础 `AppIntent`（截图识别、文本分析、剪贴板识别），可配合 iPhone 快捷指令「截屏 → CleanStudy」绑定动作按钮或轻点背面。
  - `HistoryStore` & `SettingsStore`：本地 JSON 历史记录持久化（最多 200 条、支持置顶与全文检索）及设置持久化。

### 2. 已验证（云端 CI 实证）

以 GitHub Actions Run [`52318190852`](https://github.com/hou-520-jun/CleanStudy/actions/runs/52318190852)（Commit `268d8a8d`，`macos-15` / Xcode 16.4 / `iphonesimulator18.5`）的真实日志为准：

- **4 个 Target 编译通过**：`CleanStudyCore`、`CleanStudyShareExtension`、`CleanStudy`、`CleanStudyTests` 均在 iOS 18 Simulator SDK 下编译成功。
- **9 个单元测试全部通过**：`CleanStudyTests` 脱离主 App 宿主独立运行于模拟器，执行 **9** 个测试、通过 **9** 个、失败 **0** 个（`AIAssistantTests` 3/3、`AppGroupInboxTests` 3/3、`HistoryStoreTests` 1/1、`ParagraphMergerTests` 2/2）。
- **模拟器安装与扩展元数据检查通过**：`xcrun simctl install` 成功将 `CleanStudy.app` 安装到 iOS 18.6 模拟器（`iPhone 16`），`plutil -p` 实测确认已安装容器内 `CleanStudyShareExtension.appex/Info.plist` 完整包含 `NSExtensionPointIdentifier`（`com.apple.share-services`）与 `NSExtensionPrincipalClass`（`CleanStudyShareExtension.ShareViewController`）。

> 以上云端 CI 结果仅证明编译、核心逻辑单测与模拟器安装打包无误，**不代表整个 App 已完成真机验收**。

### 3. 待验证（需真实 iPhone 与实际环境确认）

以下能力受模拟器或本地环境限制，尚未在真实 iPhone（计划在 **iPhone 17 Pro** 与 **iPhone 12**）上完成真机实测：

- Apple `Translation` 框架在真机上的离线语言包首次下载弹窗、离线翻译速度与实际译文质量；
- `VisionOCRService` 在真实复杂网页、PDF、App 截图下的识别准确率与内存占用；
- `AppIntents`（`AnalyzeScreenshotIntent` 等）在真实 Siri 与「快捷指令 + 动作按钮/轻点背面」链路下的端到端唤醒表现；
- `CleanStudyShareExtension` 在 Safari / 相册 / 社交 App 中的真实系统分享、App Group 跨进程数据交接与 `cleanstudy://inbox` 回跳主 App 行为；
- 不同 Apple Developer 账号类型（个人免费账号 vs 付费开发者账号）在真机签名、App Groups 与 Share Extension 能力上的实际限制与调试路径；
- 应用图标资源补齐（当前 `AppIcon.appiconset` 暂未放置实际 `1024x1024` 图标文件）。

### 4. 未来规划（Roadmap · 尚未实现）

- **V1.5 系统工具化最小闭环**：为 `HistoryStore` 增加 `NSFileCoordinator` 多进程文件协调，补充 `StudyRecordEntity` 及面向特定场景的 `AppIntent`（如直接翻译刚分享内容、接着上次学习记录继续提问）。
- **外部 AI 协作与多轮上下文**：研究直接跳转/唤起手机已安装的第三方 AI 应用、将回答带回 CleanStudy 沉淀，以及进一步完善多轮学习上下文管理。
- **低侵入动态屏幕感知研究**：在充分评估功耗、内存与系统权限的前提下，探索专注阅读场景下的屏幕变化感知方案。

---

## 项目结构

```text
CleanStudy/
├── project.yml                         # XcodeGen 工程配置（4 个 Target）
├── .github/workflows/ios-build.yml     # 云端 CI：Ubuntu 静态检查 + macOS 编译/单测/安装校验
├── CleanStudyCore/                     # 共享核心框架（Models / OCR / Translation / NLP & AI / Storage）
├── CleanStudy/                         # iOS 主 App（SwiftUI / AppState / AppIntents）
├── CleanStudyShareExtension/           # 系统 Share Sheet 扩展
├── CleanStudyTests/                    # XCTest 核心逻辑单元测试
└── scripts/verify_project.py           # 跨平台静态校验脚本（文件结构、plist、括号平衡、密钥扫描）
```

---

## 本地生成工程与编译（macOS / Xcode 16+）

```bash
brew install xcodegen
xcodegen generate
open CleanStudy.xcodeproj
```

1. 在 Xcode 中分别检查 `CleanStudy` 与 `CleanStudyShareExtension` 的 **Signing & Capabilities** 配置。
2. 如需测试完整跨进程分享功能，需确保两个 Target 的 **App Groups** 均为 `group.com.cleanstudy.shared`（不同 Apple 账号类型的真机能力差异待真机实测验证）。
3. 选择 iOS 18+ 真机（或模拟器，注：模拟器不支持 Apple 离线翻译语言包）运行与测试。

---

## 项目发起与研发协作

本项目采用 **AI 辅助研发** 模式，并作为个人开源项目持续维护与长期迭代（本次开源是阶段性公开节点，而非功能封板）。

- **项目发起人 / 产品负责人 / AI 协作研发负责人**：`hou-520-jun`
  - **产品定义与方向决策**：提出 CleanStudy 最初的产品构想、核心学习场景与长期演进方向，持续参与调研、使用场景分析与技术路线取舍，并根据实际验证反馈调整产品定位和开发优先级。
  - **AI 协作组织与交叉验证**：组织并协调多种 AI 能力参与技术研究、方案讨论、代码实现、测试与审查，推动不同方案与观点之间的交叉验证，而非直接采信单一输出。
  - **工程审查与质量把关**：对技术方案与结论保持独立审查，持续追问依据、识别风险、纠正不合理或未经验证的判断；以真实编译、单元测试、产物检查与实证日志作为推进开发与调整方向的核心依据。

---

## License

本项目采用 [MIT License](LICENSE) 开源。
