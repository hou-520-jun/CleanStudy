# CleanStudy（净学）

[![iOS Build & Test](https://github.com/hou-520-jun/CleanStudy/actions/workflows/ios-build.yml/badge.svg)](https://github.com/hou-520-jun/CleanStudy/actions/workflows/ios-build.yml)

**CleanStudy（净学）** 是一个以 **iOS 18+ 及老机型** 为起点的开源个人智能工具与连接层项目：从端侧截图 OCR、段落重组与离线翻译出发，正在演进为连接用户内容、不同 AI 服务、任务上下文与个人知识的开放式智能平台。

---

## 为什么开发 CleanStudy

在日常手机阅读、学习与信息处理中，用户经常遇到同一类割裂问题：
- 截图、网页段落、剪贴板片段和学习记录分散在不同应用里，每次向 AI 提问都要重新复制背景信息；
- 用户手机上通常已安装多个消费者 AI App（如千问、豆包、元宝、ChatGPT、Gemini），却很难在同一份任务上下文中协同使用或对比回答；
- 许多工具强行绑定单一云端厂商，或要求普通用户先申请并配置 API Key，使用门槛高；
- AI 生成的回答与原始事实、用户自己确认的结论混在一起，难以长期沉淀为可信的个人知识。

CleanStudy 希望解决的，正是**“跨应用信息碎片化、AI 服务割裂、上下文不可携带与知识难以沉淀”**这四个真实问题。

---

## 长期产品定位与愿景

> **声明**：以下描述的是 CleanStudy 的**长期产品愿景与演进方向**，而非当前版本已经全部具备的功能。当前已实现与已验证的能力请见下文「[阶段研发成果](#阶段研发成果)」与「[事实边界与验证状态](#事实边界与验证状态)」。

CleanStudy 的长期定位是：**一个开放式个人智能连接层，以个人智能助手为统一入口，连接用户的内容、不同 AI 服务、工具、任务上下文和个人知识。**

### 核心体验：一个入口，三种工作模式

| 工作模式 | 定位 | 典型能力（含当前基础与未来规划） |
| --- | --- | --- |
| **工具模式** | 快速获取与预处理 | 截图 OCR、段落重组、离线/自定义翻译、智能内容识别与操作建议、剪贴板处理、快速保存 |
| **AI 模式** | 任务理解与多 AI 协作 | 统一任务上下文（`ContextPacket`）、单/多 AI 问答、外部 AI 回答回填与可信度分级、引导式学习 |
| **知识模式** | 沉淀、检索与复习 | 个人知识库、分类与标签、全文检索、收藏置顶、持续复习与长期知识积累 |

### 长期七项核心能力

| # | 核心能力 | 当前真实状态 |
| --- | --- | --- |
| 1 | **智能内容识别与操作建议** | 已在 `CleanStudyCore` 实现基础模型与本地识别引擎（V1.6 前置），**尚未接入 SwiftUI 界面** |
| 2 | **个人知识库** | 已有 `StudyRecord` 与 `HistoryStore` 本地记录基础（V1.5），分类/标签/复习等知识库能力**规划中** |
| 3 | **多 AI 对比回答与协作** | 已有 `QAMessage.sourceLabel`、`KnowledgeTrustLevel` 与 `ContextPacket` 协议（V1.5），多 AI 并排对比界面**规划中** |
| 4 | **智能剪贴板** | 已有手动剪贴板读取入口（V1），识别联动为**规划中**（坚持用户主动触发，不做后台静默监听） |
| 5 | **交互式学习模式** | 已有 `AIQuickAction` 提示词模板基础（V1），分步交互式学习流**规划中** |
| 6 | **AI 连接器能力中心** | 已在 `CleanStudyCore` 实现能力描述模型与初始 6 类连接器登记表（V1.6 前置），**尚未接入界面与真机实测** |
| 7 | **隐私保护中心** | 已有 API Key 仅存 Keychain 与外发前 Prompt 预览基础（V1），独立隐私保护中心**规划中** |

---

## 行业背景与产品差异

当前行业正在从“单一 AI 聊天框”向**系统级 AI 接入、跨工具协作与智能体（Agent）工作流**演进。例如，Apple 在 **iOS 18**（配合 iPadOS 18 与 macOS Sequoia）通过 **Apple Intelligence** 在系统层集成了第三方 AI 能力（如 Siri 与系统级 Writing Tools 接入 ChatGPT，并在外发请求前征求用户明确确认，且系统级 Apple Intelligence 特性要求 A17 Pro / M1 及以上硬件）。

需要**严格区分**系统级能力与 CleanStudy 的应用层定位：
- **CleanStudy 不具备、也不宣称具备苹果系统级 AI 权限**；CleanStudy 不绕过 iOS 沙盒，不承诺后台读屏、静默操控其他 App 或未经支持的自动提交与自动接收。
- CleanStudy 选择的是**应用层开放连接路线**：通过用户主动分享、粘贴、截图或快捷指令触发，让任何支持 iOS 18+ 的设备（包括无法运行 Apple Intelligence 的老机型）也能整理上下文并连接多种 AI。

CleanStudy 的长期差异化方向集中在七点：
1. **用户拥有自己的统一任务上下文**：上下文结构与历史属于用户本地记录，而不是锁在某家聊天记录里。
2. **用户自由选择不同 AI 引擎**：同一份任务上下文可分发给不同 AI 或用于交叉对比。
3. **不强制绑定某一家服务商**：连接器按能力描述接入，可替换、可扩展。
4. **普通用户优先使用已安装的消费者 AI App，免配置 API Key**：不强制要求普通用户注册开发者账号或填写 API Key。
5. **官方 API 作为高级可选路径**：有需要时可配置 OpenAI 兼容端点或局域网本地模型（如 Ollama），且明确区分“消费者会员权益”与“第三方可调用 API 权限”。
6. **用户主动授权、隐私优先**：外发内容可见、可控，原始事实与 AI 生成内容严格隔离。
7. **任务结果逐渐积累为个人知识**：从一次次问答中沉淀出用户已确认的结论，而非一次性对话。

---

## 阶段研发成果

以下阶段划分严格依据仓库实际 Git 提交、源代码与测试记录。**请注意**：当前 `main` 分支仅包含 **V1 稳定基线**；V1.5 与 V1.6 前置代码分别位于独立研发分支，尚未完成真机验收，因此暂未合并进 `main`：

### V1：基础工具与 iOS 工程能力（当前 `main` 默认分支稳定基线）
- **端侧 OCR 与段落重组（`CleanStudyCore`）**：`VisionOCRService` 基于 Apple `Vision`（`VNRecognizeTextRequest` `.accurate` 模式）识别图片文字并处理方向映射；`ParagraphMerger` 基于归一化坐标实现同行合并、行距聚类与跨行连字符拼接。
- **双模式翻译架构（`CleanStudyCore` + `CleanStudy`）**：接入 Apple `Translation`（`LanguageAvailability` + `.translationTask` 离线翻译与语言包引导），提供可选的 `OpenAICompatibleTranslationService` 及模拟器降级提示 `OfflineFallbackTranslationService`。
- **本地词句分析与问答入口**：`LocalTextAnalyzer` 基于 Apple `NaturalLanguage` 提供确定性的本地分句与实词词性标注（明确标注为非生成式 AI）；`PromptBuilder` 支持一键拼装 Prompt；`OpenAICompatibleAIAssistant` 支持可选自定义 API（API Key 仅存于 `KeychainStore`）。
- **跨应用入口与本地存储**：`CleanStudyShareExtension`（通过 `AppGroupInbox` 与 `cleanstudy://inbox` 交接）、3 个基础 `AppIntent`（`CleanStudyIntents`），以及 `HistoryStore` / `SettingsStore`。

### V1.5：任务上下文、可信度管理与并发安全（研发分支 [`feat/v1.5-task-context`](https://github.com/hou-520-jun/CleanStudy/tree/feat/v1.5-task-context) · `21533ae` · 尚未合并至 `main`）
- **便携任务上下文协议（[`docs/task-context-spec.md`](https://github.com/hou-520-jun/CleanStudy/blob/feat/v1.5-task-context/docs/task-context-spec.md)，位于 V1.5 研发分支）**：在 `StudyRecord` 中引入 `taskGoal`（任务目标）与 `confirmedSummary`（用户已确认结论），并通过 `PromptBuilder.buildPortableContextPacket` 生成结构化上下文包，供外部 AI App 与 HTTP API 共享。
- **四级可信度分级（`KnowledgeTrustLevel`）与外部 AI 回填闭环**：区分 `originalFact`（原始事实）、`aiGenerated`（AI 生成 · 待核实）、`userConfirmed`（用户已确认）与 `unverifiedNote`（待验证笔记），支持将外部 AI 的回答回填到同一条 `StudyRecord` 并按需确认升格。
- **跨进程与并发安全优化**：`HistoryStore` 采用 `NSLock` + POSIX `flock` 原子事务保护历史记录读写；同时确认目前仅主 App 读写 `history.json`，Share Extension 与 `AppIntents` 只读写 `AppGroupInbox`。

### V1.6 前置：产品蓝图、智能内容识别与 AI 连接器模型（研发分支 [`feat/v1.6-content-recognition-connectors`](https://github.com/hou-520-jun/CleanStudy/tree/feat/v1.6-content-recognition-connectors) · 代码 `2e4f035` · 尚未合并至 `main`）
- **产品长期蓝图（[`docs/product-blueprint.md`](docs/product-blueprint.md)，已同步至 `main`）**：系统化梳理长期定位、三种工作模式、七项核心能力、免 Key 原则、平台边界与分阶段路线。
- **智能内容识别与操作建议（`ContentRecognitionModels` / `LocalContentRecognizer`）**：
  - 纯 `Foundation`、零外部依赖、不引入重型本地模型框架；
  - 支持多标签识别（英文段落、代码、题目或问题、数学公式或专业概念、URL/链接、普通通用文本、不确定），输出结构化置信度、判断依据与差异化操作建议；
  - 内置防误判护栏：不因单个问号直接判定为题目，不因短英文/品牌名误判为英文段落，代码中的英文注释/字符串/语句行不误判为英文段落，低置信度时保守返回不确定并提示确认。
- **AI 连接器能力描述模型（`AIConnectorModels` / `AIConnectorRegistry`）**：
  - 定义 `AIConnectorDescriptor` 与五种验证状态（`已验证支持`、`已验证不支持`、`需要用户手动操作`、`有条件支持`、`尚未验证`）；
  - 初始登记 6 类连接器：**千问、豆包、元宝、ChatGPT、Gemini**（消费者 App，免 API Key，需用户手动交互，不支持自动提交）与 **自定义 API 连接器**（`custom-openai-api`）；
  - 严格隔离平台结论（iOS 与 Android 分别记录，Android 端全部能力诚实标记为 `尚未验证`）。

---

## 事实边界与验证状态

以下严格区分当前各能力的真实完成度与验证层级（不将模拟器 CI 包装为真机验收）：

### 1. 已实现并通过单元测试（云端模拟器 XCTest）
- **`main` 稳定基线（V1）**：依据 GitHub Actions Run [`52318190852`](https://github.com/hou-520-jun/CleanStudy/actions/runs/52318190852)（Commit `268d8a8d`，`macos-15` / Xcode 16.4 / `iphonesimulator18.5`），**9 / 9** 单测通过（`AIAssistantTests` 3/3、`AppGroupInboxTests` 3/3、`HistoryStoreTests` 1/1、`ParagraphMergerTests` 2/2）。
- **`feat/v1.5-task-context` 研发分支（V1.5）**：依据 GitHub Actions Run [`52546479369`](https://github.com/hou-520-jun/CleanStudy/actions/runs/52546479369)（Commit `21533ae`），**15 / 15** 单测通过（含并发原子事务与任务上下文测试）。
- **`feat/v1.6-content-recognition-connectors` 研发分支（V1.6 前置）**：依据 GitHub Actions Run [`52664079784`](https://github.com/hou-520-jun/CleanStudy/actions/runs/52664079784)（代码 Commit `2e4f035`，`macos-15` / Xcode 16.4 / `iPhone 16 · iOS 18.6` 模拟器），**全量 32 / 32 单测通过（0 失败，耗时 `1.967s`）**：
  - `AIAssistantTests`：3 / 3（本地词句分析、URL 规范化）
  - `AIConnectorTests`：6 / 6（6 类初始连接器、五态验证、平台隔离、消费者 App 与 API 差异、扩展与编解码兼容）
  - `AppGroupInboxTests`：3 / 3（剪贴板与分享收件箱队列）
  - `ContentRecognitionTests`：11 / 11（多标签识别、防误判护栏、不确定态、操作建议、`StudyRecord` 桥接）
  - `HistoryStoreTests`：3 / 3（并发写入、检索、置顶与删除）
  - `ParagraphMergerTests`：2 / 2（段落合并与拆分）
  - `TaskContextTests`：4 / 4（V1 兼容解码、`ContextPacket` 分段、外部回填与可信度升格）

### 2. 已编译与模拟器安装验证（云端 CI）
- `CleanStudyCore`、`CleanStudy`、`CleanStudyShareExtension`、`CleanStudyTests` **4 个 Target 均在 iOS 18 Simulator SDK 下编译通过**；
- `xcrun simctl install` 成功将 `CleanStudy.app` 安装至 iOS 18.6 模拟器，并通过 `plutil -p` 确认已安装容器内的 `CleanStudyShareExtension.appex/Info.plist` 元数据完整。

### 3. 已实现核心逻辑但尚未接入 UI
- V1.6 前置新增的 `LocalContentRecognizer` 与 `AIConnectorRegistry` 目前位于 `CleanStudyCore` 框架层，**尚未接入 SwiftUI 主界面、Share Extension 或快捷指令流程**。

### 4. 尚未完成真机验证的能力
- Apple `Translation` 框架在真实 iPhone 上的离线语言包下载弹窗、速度与译文质量；
- `VisionOCRService` 在真实复杂网页、PDF 与长截图下的准确率与内存占用；
- `CleanStudyShareExtension` 与 `AppIntents` 在真机上的端到端跨进程交接与 `cleanstudy://inbox` 唤醒表现；
- 5 家消费者 AI App（千问、豆包、元宝、ChatGPT、Gemini）在真实 iOS 18 设备上的 URL Scheme / Universal Link 唤起行为（目前在 `AIConnectorRegistry` 中诚实标为 `尚未验证`）；
- 不同 Apple 开发者账号类型在真机签名、App Groups 权限上的差异，以及 `AppIcon.appiconset` 正式图标资源补齐。

### 5. 仅在产品蓝图中规划、尚未开发的能力
- 个人知识库（主题分类、标签体系、知识卡片与复习机制）；
- 多 AI 并排对比回答视图与协作路由调度；
- 智能剪贴板内容识别联动、交互式学习模式与独立隐私保护中心；
- OpenAI 兼容接口的多模态图片输入组装；
- Android 独立客户端工程。

---

## 未来架构方向（规划中 · 尚未实现）

在后续演进中，CleanStudy 计划围绕以下五个方向逐步展开（当前仅作为架构原则与蓝图记录，**尚未实现**）：

1. **多 AI 任务路由与协作**：根据内容类型、任务目标与用户偏好，在同一任务下协调多个消费者 AI App 或可选 API 协同作答与交叉验证。
2. **声明式连接器与统一能力描述**：由 `AIConnectorDescriptor` 驱动连接器的发现、能力提示与安全降级，不硬编码单一厂商。
3. **计划 — 用户确认 — 执行 — 结果回填的透明闭环**：由内容识别给出推荐操作，由用户明确确认后触发分享或请求，再将外部回答按可信度分级回填沉淀。
4. **统一任务生命周期与个人知识积累**：打通“临时输入 → 任务上下文 → 多轮确认结论 → 个人知识库复习”的完整生命周期。
5. **iOS 与 Android 长期协同**：当前保持 **iOS（18.0+）为唯一研发平台，暂不启动 Android 工程**；未来两端将尽量共享任务上下文 JSON、`ContentRecognitionResult` 与 `AIConnectorDescriptor` 数据规范，同时严格尊重各自操作系统的沙盒与公开接口边界（不将 iOS 端能力结论直接套用于 Android）。

---

## 项目结构与文档

```text
CleanStudy/                             # 当前 main 默认分支目录结构
├── project.yml                         # XcodeGen 工程配置（4 个 Target）
├── .github/workflows/ios-build.yml     # 云端 CI：静态校验 + macOS 编译/单测/安装校验
├── docs/
│   └── product-blueprint.md            # 产品长期蓝图（定位、三模式、七大能力、路线图）
├── CleanStudyCore/                     # 共享核心框架（Models / Services / Storage）
├── CleanStudy/                         # iOS 主 App（SwiftUI / AppState / AppIntents）
├── CleanStudyShareExtension/           # 系统 Share Sheet 扩展
├── CleanStudyTests/                    # XCTest 核心逻辑单元测试（main 9 项；V1.6 分支 32 项）
└── scripts/verify_project.py           # 跨平台静态校验脚本（布局、plist、括号平衡、密钥扫描）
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
4. 任意平台（Windows / macOS / Linux）均可先运行静态结构校验：

```bash
python3 scripts/verify_project.py
```

---

## 项目发起与研发协作

本项目采用 **AI 辅助研发** 模式，并作为个人开源项目持续维护与长期迭代（当前公开仓库处于持续演进阶段，而非功能封板）。

- **项目发起人 / 产品负责人 / AI 协作研发负责人**：`hou-520-jun`
  - **产品定义与方向决策**：提出 CleanStudy 最初的产品构想、核心学习场景与长期演进方向，持续参与调研、使用场景分析与技术路线取舍，并根据实际验证反馈调整产品定位和开发优先级。
  - **AI 协作组织与交叉验证**：组织并协调多种 AI 能力参与技术研究、方案讨论、代码实现、测试与审查，推动不同方案与观点之间的交叉验证，而非直接采信单一输出。
  - **工程审查与质量把关**：对技术方案与结论保持独立审查，持续追问依据、识别风险、纠正不合理或未经验证的判断；以真实编译、单元测试、产物检查与实证日志作为推进开发与调整方向的核心依据。

---

## License

本项目采用 [MIT License](LICENSE) 开源。
