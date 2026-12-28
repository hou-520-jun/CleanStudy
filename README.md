# CleanStudy（净学）

CleanStudy 是一个面向 iOS 18+ 的**跨应用免费优先智能学习助手**：当你在 iPhone 上使用其他 App 时，可以通过一键截屏或系统分享快速抓取屏幕/图片中的英文，完成端侧 OCR 识别、段落重组、原文与中文对照翻译、AI 问答（解释/总结/词汇/追问）、复制、分享以及最近记录管理。

---

## 参考项目调研与 iOS 最佳「一键调用」取舍

在设计 CleanStudy 时，结合 iOS 沙盒限制对比了四个开源项目：

1. **OnscreenTranslator**（`yeshengliu/OnscreenTranslator`）：在 iOS 上通过「快捷指令截屏 → AppIntent 接收图片 → 动作按钮 / 轻点背面触发」实现跨应用屏幕翻译。**CleanStudy 采纳了其无侵入的系统级触发链路**，但将原本「仅生成覆盖译文图片」改造为**结构化中英双语对照卡片 + 可复制文本 + 紧接着向 AI 提问 + 历史沉淀**。
2. **Translate Screen / ScreenTranslator**：桌面端（macOS / Windows）常见「框选屏幕区域 + 悬浮窗翻译」。iOS 第三方 App 无法在其他 App 之上绘制悬浮窗或静默截屏，因此 CleanStudy 改用**快捷指令一键截屏直达主 App**与**系统 Share Sheet**来达到接近的流畅度。
3. **Runse**（`madeye/runse`）：通过 iOS 分享扩展 + 预设 Prompt + OpenAI 兼容接口 + Keychain 存储密钥处理选中文本。**CleanStudy 吸收了其 Share Extension 与 Keychain 安全模型**，同时把默认体验改为**完全免费、端侧离线优先**，避免未经同意产生付费 API 开销。

### CleanStudy 的三入口跨应用体验

1. **入口 A（最推荐 · 任意 App 一键截屏）**：`AppIntents`（`AnalyzeScreenshotIntent` + `openAppWhenRun = true`），配合 2 步 iOS 快捷指令（「截屏」→「CleanStudy：识别并翻译屏幕截图」），绑定到 **Action Button（动作按钮）** 或 **Back Tap（轻点背面）**。
2. **入口 B（系统分享菜单）**：`CleanStudyShareExtension` 支持在 Safari、相册、PDF、社交 App 中直接分享图片或文本到 CleanStudy，经 App Group（`group.com.cleanstudy.shared`）收件箱与 `cleanstudy://inbox` 深链自动导入。
3. **入口 C（App 内快速导入）**：一键读取剪贴板图片/文本、相册选图（`PhotosPicker`）、手动输入英文，以及内置示例卡片。

---

## 免费优先与隐私原则

- **OCR 识别**：Apple `Vision`（`VNRecognizeTextRequest`，端侧免费离线）+ `ParagraphMerger`（按视觉坐标合并行、拼接连字符断词）。
- **英译中**：默认使用 Apple `Translation` 框架（iOS 18+ 真机端侧免费离线）；在模拟器或未下载语言包时自动降级为提示或触发系统语言包下载；也支持用户自愿配置自定义 OpenAI 兼容接口。
- **AI 提问**：默认使用 `LocalFreeStudyAssistant`（基于 Apple `NaturalLanguage` 端侧免费分析句式、提取核心词汇、生成总结，并提供「一键复制完整提问 Prompt」零成本转发到外部免费 AI App）；如需联网大模型或本地 Ollama，可在「配置」中开启自定义 OpenAI 兼容接口（API Key 仅存 iOS Keychain）。

---

## 项目结构

```text
CleanStudy/
├── project.yml                         # XcodeGen 工程定义
├── .github/workflows/ios-build.yml     # macOS-15 GitHub Actions 编译与单测 CI
├── CleanStudyCore/                     # 共享核心框架（Models / OCR / Translation / AI / Storage）
├── CleanStudy/                         # iOS 主 App（SwiftUI + AppIntents）
├── CleanStudyShareExtension/           # 系统 Share Sheet 扩展
├── CleanStudyTests/                    # XCTest 单元测试
└── scripts/verify_project.py           # 跨平台静态校验脚本
```

---

## 如何编译与真机体验

> 当前工作区位于 Windows，无法直接运行 Xcode。请在 **macOS（Xcode 16+ / iOS 18 SDK）** 或直接推送到 GitHub 触发 `.github/workflows/ios-build.yml` 进行编译与测试。

### 1. 在 macOS 上生成工程并运行

```bash
brew install xcodegen
xcodegen generate
open CleanStudy.xcodeproj
```

1. 在 Xcode 中分别选中 `CleanStudy` 与 `CleanStudyShareExtension` targets，在 **Signing & Capabilities** 中配置你的 Apple Developer Team，并确认两者的 **App Groups** 均为 `group.com.cleanstudy.shared`（免费个人 Apple ID 也可真机调试，若个人免费账号不支持自定义 App Group，可先在真机上测试主 App + 快捷指令截屏入口）。
2. 选择真机（推荐 iOS 18+）运行 `CleanStudy`。
3. 在 iPhone「快捷指令」App 中创建 2 步快捷指令：
   - 动作 1：`截屏`
   - 动作 2：`识别并翻译屏幕截图`（CleanStudy），输入选择 `截屏`
4. 在「设置 → 动作按钮」或「设置 → 辅助功能 → 触控 → 轻点背面」绑定该快捷指令，即可在任意 App 中一键抓屏学习。

### 2. 运行单元测验（macOS）

```bash
xcodebuild test \
  -project CleanStudy.xcodeproj \
  -scheme CleanStudy \
  -destination 'platform=iOS Simulator,name=iPhone 16,OS=latest' \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO
```
