import AppIntents
import Foundation
import UIKit
import UniformTypeIdentifiers
import CleanStudyCore

/// Primary one-tap screenshot intent: pair with iOS Shortcut ("Take Screenshot" -> "CleanStudy")
/// and assign to Action Button or Back Tap for instant cross-app screen capture.
public struct AnalyzeScreenshotIntent: AppIntent {
    public static let title: LocalizedStringResource = "识别并翻译屏幕截图"
    public static let description = IntentDescription("接收快捷指令传入的截图，在 CleanStudy 中自动进行 OCR 识别、中英对照翻译并支持 AI 提问。")
    public static let openAppWhenRun: Bool = true

    @Parameter(
        title: "截图或图片",
        description: "通常连接「截屏」动作的输出",
        supportedContentTypes: [.image]
    )
    public var imageFile: IntentFile

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let data = imageFile.data
        let inbox = AppGroupInbox()
        try inbox.saveImageCapture(data, source: .shortcutScreenshot)
        await AppState.active?.consumePendingInboxIfNeeded()
        return .result()
    }
}

/// Secondary intent for selected text passed from Shortcuts.
public struct AnalyzeTextIntent: AppIntent {
    public static let title: LocalizedStringResource = "翻译并解析英文文本"
    public static let description = IntentDescription("将选中或传入的英文文本发送到 CleanStudy 进行双语对照与 AI 提问。")
    public static let openAppWhenRun: Bool = true

    @Parameter(title: "英文内容")
    public var text: String

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let inbox = AppGroupInbox()
        try inbox.saveTextCapture(text, source: .shortcutScreenshot)
        await AppState.active?.consumePendingInboxIfNeeded()
        return .result()
    }
}

/// Zero-parameter intent for instant clipboard capture via Shortcuts or Spotlight.
public struct ImportClipboardIntent: AppIntent {
    public static let title: LocalizedStringResource = "识别剪贴板内容"
    public static let description = IntentDescription("打开 CleanStudy 并自动识别当前剪贴板中的图片或英文文本。")
    public static let openAppWhenRun: Bool = true

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let inbox = AppGroupInbox()
        try inbox.saveClipboardRequest(source: .clipboard)
        await AppState.active?.consumePendingInboxIfNeeded()
        return .result()
    }
}

public struct CleanStudyShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ImportClipboardIntent(),
            phrases: [
                "用 \(.applicationName) 识别剪贴板",
                "在 \(.applicationName) 中翻译剪贴板"
            ],
            shortTitle: "识别剪贴板",
            systemImageName: "doc.on.clipboard"
        )
    }
}
