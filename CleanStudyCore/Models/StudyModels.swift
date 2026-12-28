import Foundation

/// Normalized bounding box in Vision coordinate space (origin at bottom-left, values 0...1).
public struct NormalizedRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Single recognized text observation from OCR.
public struct OCRBlock: Codable, Equatable, Hashable, Sendable {
    public var text: String
    public var boundingBox: NormalizedRect
    public var confidence: Float

    public init(text: String, boundingBox: NormalizedRect, confidence: Float) {
        self.text = text
        self.boundingBox = boundingBox
        self.confidence = confidence
    }
}

/// One aligned original + translated paragraph pair.
public struct BilingualSegment: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var original: String
    public var translated: String

    public init(id: UUID = UUID(), original: String, translated: String = "") {
        self.id = id
        self.original = original
        self.translated = translated
    }
}

/// A single turn in the study AI Q&A thread.
public struct QAMessage: Identifiable, Codable, Equatable, Hashable, Sendable {
    public enum Role: String, Codable, Sendable {
        case user
        case assistant
    }

    public var id: UUID
    public var role: Role
    public var content: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        role: Role,
        content: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.createdAt = createdAt
    }
}

/// Where the captured study content originated.
public enum CaptureSource: String, Codable, CaseIterable, Sendable {
    case shortcutScreenshot
    case shareExtension
    case photoLibrary
    case clipboard
    case manualText
    case sample

    public var displayName: String {
        switch self {
        case .shortcutScreenshot: return "一键截屏"
        case .shareExtension: return "系统分享"
        case .photoLibrary: return "相册选图"
        case .clipboard: return "剪贴板"
        case .manualText: return "手动输入"
        case .sample: return "内置示例"
        }
    }

    public var systemImage: String {
        switch self {
        case .shortcutScreenshot: return "bolt.circle"
        case .shareExtension: return "square.and.arrow.up"
        case .photoLibrary: return "photo"
        case .clipboard: return "doc.on.clipboard"
        case .manualText: return "text.cursor"
        case .sample: return "sparkles"
        }
    }
}

/// Persisted study session containing OCR segments, translations, and AI Q&A history.
public struct StudyRecord: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var source: CaptureSource
    public var title: String
    public var segments: [BilingualSegment]
    public var qaMessages: [QAMessage]
    public var isPinned: Bool
    public var translationEngineLabel: String

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        source: CaptureSource,
        title: String,
        segments: [BilingualSegment],
        qaMessages: [QAMessage] = [],
        isPinned: Bool = false,
        translationEngineLabel: String = "Apple 离线翻译"
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.source = source
        self.title = title
        self.segments = segments
        self.qaMessages = qaMessages
        self.isPinned = isPinned
        self.translationEngineLabel = translationEngineLabel
    }

    public var fullOriginalText: String {
        segments.map(\.original).filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    public var fullTranslatedText: String {
        segments.map(\.translated).filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    public var bilingualMarkdown: String {
        segments
            .map { segment in
                let orig = segment.original.trimmingCharacters(in: .whitespacesAndNewlines)
                let trans = segment.translated.trimmingCharacters(in: .whitespacesAndNewlines)
                if trans.isEmpty {
                    return orig
                }
                return "\(orig)\n\(trans)"
            }
            .joined(separator: "\n\n")
    }

    public static func makeTitle(from text: String) -> String {
        let trimmed = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "未命名学习记录" }
        if trimmed.count <= 42 {
            return trimmed
        }
        return String(trimmed.prefix(42)) + "..."
    }
}

/// Workspace display mode for bilingual cards.
public enum DisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case bilingual
    case translatedOnly
    case originalOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .bilingual: return "对照"
        case .translatedOnly: return "仅译文"
        case .originalOnly: return "仅原文"
        }
    }
}

/// One-tap AI study actions.
public enum AIQuickAction: String, CaseIterable, Identifiable, Sendable {
    case explain
    case summarize
    case vocabulary
    case keyPoints

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .explain: return "详细解释"
        case .summarize: return "一句话总结"
        case .vocabulary: return "核心词汇"
        case .keyPoints: return "要点拆解"
        }
    }

    public var promptText: String {
        switch self {
        case .explain:
            return "请用清晰易懂的中文逐句/逐段解释这段英文的含义、语法结构与语境。"
        case .summarize:
            return "请用中文总结这段英文的核心主旨，控制在 3 句话以内。"
        case .vocabulary:
            return "请提取这段英文中的重点词汇或短语，给出音标/词性、中文释义和结合上下文的用法。"
        case .keyPoints:
            return "请用条理清晰的要点列表提炼这段内容的关键信息，并在最后给出一个可执行的复习问题。"
        }
    }
}
