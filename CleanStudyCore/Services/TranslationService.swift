import Foundation
#if canImport(Translation)
import Translation
#endif

public enum TranslationEngineKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case appleOnDevice
    case openAICompatible
    case offlineFallback

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .appleOnDevice:
            return "Apple 系统离线翻译（免费）"
        case .openAICompatible:
            return "自定义 OpenAI 兼容接口"
        case .offlineFallback:
            return "仅原文 / 离线占位模式"
        }
    }
}

public enum TranslationServiceError: LocalizedError, Sendable {
    case emptyInput
    case languagePackNotInstalled
    case unsupportedOnDevice
    case missingEndpointConfiguration
    case invalidServerResponse(String)

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "没有可翻译的文本。"
        case .languagePackNotInstalled:
            return "系统离线翻译语言包尚未下载，请在弹出的系统提示中下载英文/中文语言包。"
        case .unsupportedOnDevice:
            return "当前设备或模拟器暂不支持 Apple 离线翻译（iOS Simulator 不支持该系统服务，真机 iOS 18+ 可用）。"
        case .missingEndpointConfiguration:
            return "未配置自定义翻译接口地址，已保留原文。"
        case .invalidServerResponse(let detail):
            return "自定义翻译接口返回异常：\(detail)"
        }
    }
}

public protocol TextTranslationService: Sendable {
    func translateParagraphs(_ paragraphs: [String]) async throws -> [String]
}

/// Availability status for Apple on-device Translation framework (iOS 18+).
public enum AppleTranslationAvailability: Sendable {
    case installed
    case needsDownload
    case unsupported
}

/// Checks Apple on-device translation language pack availability (iOS 18+).
/// Actual translation must be driven by SwiftUI `.translationTask(configuration)` on iOS 18.
public enum AppleOnDeviceTranslationService {
    public static func checkAvailability(
        source: Locale.Language = Locale.Language(identifier: "en"),
        target: Locale.Language = Locale.Language(identifier: "zh-Hans")
    ) async -> AppleTranslationAvailability {
        #if canImport(Translation)
        if #available(iOS 18.0, *) {
            let availability = LanguageAvailability()
            let status = await availability.status(from: source, to: target)
            switch status {
            case .installed:
                return .installed
            case .supported:
                return .needsDownload
            case .unsupported:
                return .unsupported
            @unknown default:
                return .unsupported
            }
        }
        return .unsupported
        #else
        return .unsupported
        #endif
    }
}

/// Graceful fallback used in iOS Simulator or when user prefers OCR-only mode.
public final class OfflineFallbackTranslationService: TextTranslationService, @unchecked Sendable {
    public init() {}

    public func translateParagraphs(_ paragraphs: [String]) async throws -> [String] {
        guard !paragraphs.isEmpty else { throw TranslationServiceError.emptyInput }
        return paragraphs.map { _ in
            "【提示】当前处于离线占位/模拟器环境，暂未启用系统离线翻译；英文原文已完整保留，可直接用于复制或向 AI 提问。"
        }
    }
}

/// Optional user-configured OpenAI-compatible translation service.
public final class OpenAICompatibleTranslationService: TextTranslationService, @unchecked Sendable {
    private let config: AIProviderConfig
    private let apiKey: String?
    private let urlSession: URLSession

    public init(config: AIProviderConfig, apiKey: String?, urlSession: URLSession = .shared) {
        self.config = config
        self.apiKey = apiKey
        self.urlSession = urlSession
    }

    public func translateParagraphs(_ paragraphs: [String]) async throws -> [String] {
        guard !paragraphs.isEmpty else { throw TranslationServiceError.emptyInput }
        guard let endpoint = config.chatCompletionsURL else {
            throw TranslationServiceError.missingEndpointConfiguration
        }

        let numbered = paragraphs.enumerated()
            .map { "[\($0.offset + 1)] \($0.element)" }
            .joined(separator: "\n")

        let systemPrompt = """
        你是一个精准的英译中学习助手。请将用户提供的编号英文段落逐条翻译为自然、准确的简体中文。
        严格按照相同编号格式返回 JSON 数组（字符串数组，长度必须与输入段落数一致），不要附加多余说明。
        """

        let body: [String: Any] = [
            "model": config.model,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": numbered]
            ]
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey, !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TranslationServiceError.invalidServerResponse("无效响应")
        }
        guard (200...299).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw TranslationServiceError.invalidServerResponse(text)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw TranslationServiceError.invalidServerResponse("响应缺少 choices[0].message.content")
        }

        if let parsedArray = parseJSONStringArray(from: content), parsedArray.count == paragraphs.count {
            return parsedArray
        }

        // Fallback: split lines and strip [1] prefixes.
        let lines = content
            .components(separatedBy: .newlines)
            .map { line in
                line.replacingOccurrences(of: #"^\[\d+\]\s*"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }

        if lines.count == paragraphs.count {
            return lines
        }
        if paragraphs.count == 1 {
            return [content.trimmingCharacters(in: .whitespacesAndNewlines)]
        }

        return paragraphs.enumerated().map { idx, _ in
            idx < lines.count ? lines[idx] : content.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func parseJSONStringArray(from raw: String) -> [String]? {
        let trimmed = raw
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
              let array = try? JSONDecoder().decode([String].self, from: data) else {
            return nil
        }
        return array
    }
}
