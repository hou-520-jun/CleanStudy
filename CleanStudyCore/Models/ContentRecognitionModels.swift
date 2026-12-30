import Foundation

/// User-initiated entry point through which content enters CleanStudy.
/// Background screen reading and silent clipboard monitoring are intentionally excluded.
public enum ContentInputSource: String, Codable, CaseIterable, Hashable, Sendable {
    case clipboard
    case shareExtension
    case ocrResult
    case manualText
    case toolWorkflow

    public init(captureSource: CaptureSource) {
        switch captureSource {
        case .clipboard:
            self = .clipboard
        case .shareExtension:
            self = .shareExtension
        case .shortcutScreenshot, .photoLibrary:
            self = .ocrResult
        case .manualText:
            self = .manualText
        case .sample:
            self = .toolWorkflow
        }
    }

    public var displayName: String {
        switch self {
        case .clipboard: return "剪贴板粘贴"
        case .shareExtension: return "系统分享"
        case .ocrResult: return "截图 OCR"
        case .manualText: return "手动输入"
        case .toolWorkflow: return "工具流程"
        }
    }
}

/// Content categories recognized locally by CleanStudy.
/// A single input may match multiple kinds simultaneously (e.g., code + question).
public enum RecognizedContentKind: String, Codable, CaseIterable, Hashable, Sendable {
    case englishPassage
    case code
    case questionOrProblem
    case formulaOrConcept
    case url
    case generalText
    case uncertain

    public var displayName: String {
        switch self {
        case .englishPassage: return "英文段落"
        case .code: return "代码"
        case .questionOrProblem: return "题目或问题"
        case .formulaOrConcept: return "数学公式或专业概念"
        case .url: return "URL 或链接"
        case .generalText: return "普通通用文本"
        case .uncertain: return "不确定"
        }
    }
}

/// Discrete confidence tier derived from numeric score and ambiguity checks.
public enum ContentConfidenceLevel: String, Codable, CaseIterable, Hashable, Sendable {
    case low
    case medium
    case high

    public var displayName: String {
        switch self {
        case .low: return "低"
        case .medium: return "中"
        case .high: return "高"
        }
    }
}

/// Individual feature match supporting multi-label classification and explainable reasons.
public struct ContentFeatureMatch: Codable, Equatable, Hashable, Sendable {
    public var kind: RecognizedContentKind
    public var score: Double
    public var evidence: [String]

    public init(kind: RecognizedContentKind, score: Double, evidence: [String]) {
        self.kind = kind
        self.score = min(max(score, 0.0), 1.0)
        self.evidence = evidence
    }
}

/// Recommended next-step actions tailored to recognized content types.
public enum SuggestedActionKind: String, Codable, CaseIterable, Hashable, Sendable {
    case translate
    case explainVocabulary
    case summarize
    case explainCode
    case checkCodeIssues
    case analyzeError
    case solveStrategy
    case detailedExplanation
    case guidedLearning
    case explainConcept
    case analyzeFormula
    case giveExamples
    case analyzeLink
    case saveLink
    case askAI
    case saveToLibrary

    public var title: String {
        switch self {
        case .translate: return "翻译"
        case .explainVocabulary: return "词汇解释"
        case .summarize: return "内容总结"
        case .explainCode: return "解释代码"
        case .checkCodeIssues: return "检查问题"
        case .analyzeError: return "分析错误"
        case .solveStrategy: return "解题思路"
        case .detailedExplanation: return "详细讲解"
        case .guidedLearning: return "引导学习"
        case .explainConcept: return "概念解释"
        case .analyzeFormula: return "公式分析"
        case .giveExamples: return "举例说明"
        case .analyzeLink: return "分析链接内容"
        case .saveLink: return "保存链接"
        case .askAI: return "向 AI 提问"
        case .saveToLibrary: return "保存到记录"
        }
    }

    public var promptTemplate: String {
        switch self {
        case .translate:
            return "请将这段英文准确翻译为自然流畅的中文，并保留关键术语。"
        case .explainVocabulary:
            return "请提取这段英文中的重点词汇或短语，给出词性、中文释义及结合上下文的用法。"
        case .summarize:
            return "请用简洁清晰的中文总结这段内容的核心主旨与关键要点。"
        case .explainCode:
            return "请逐段解释这段代码的逻辑、输入输出与关键实现细节。"
        case .checkCodeIssues:
            return "请检查这段代码可能存在的边界条件、潜在缺陷或可改进之处。"
        case .analyzeError:
            return "请分析这段代码或报错信息的原因，并给出具体的排查与修复建议。"
        case .solveStrategy:
            return "请先不要直接只给答案，而是梳理这道题的解题思路与关键突破口。"
        case .detailedExplanation:
            return "请分步骤详细讲解这道题或这个问题的解答过程与原理。"
        case .guidedLearning:
            return "请通过启发式提问和分步提示，引导我自己思考并解决当前问题。"
        case .explainConcept:
            return "请用通俗易懂的语言解释其中涉及的核心概念、适用条件与常见误区。"
        case .analyzeFormula:
            return "请拆解这个公式中各个符号的含义、推导逻辑以及适用场景。"
        case .giveExamples:
            return "请结合具体且直观的例子，说明这个公式或专业概念是如何应用的。"
        case .analyzeLink:
            return "请结合我提供的链接和上下文，说明该链接可能涉及的主题与整理建议。"
        case .saveLink:
            return "建议将该链接归档保存到学习记录中，并补充一句话备注以便后续检索。"
        case .askAI:
            return "请结合以上内容，回答我当前最关心的问题。"
        case .saveToLibrary:
            return "将当前内容保存为一条学习记录，便于后续整理与复习。"
        }
    }
}

/// Concrete suggested action item ready for UI rendering, AI handoff, or knowledge storage.
public struct ContentActionSuggestion: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var kind: SuggestedActionKind
    public var title: String
    public var promptTemplate: String
    public var relatedKind: RecognizedContentKind
    public var priority: Int
    public var requiresConfirmation: Bool

    public init(
        kind: SuggestedActionKind,
        relatedKind: RecognizedContentKind,
        priority: Int,
        requiresConfirmation: Bool = false
    ) {
        self.id = "\(relatedKind.rawValue):\(kind.rawValue)"
        self.kind = kind
        self.title = kind.title
        self.promptTemplate = kind.promptTemplate
        self.relatedKind = relatedKind
        self.priority = priority
        self.requiresConfirmation = requiresConfirmation
    }
}

/// Structured output of local content recognition and action suggestion.
public struct ContentRecognitionResult: Codable, Equatable, Hashable, Sendable {
    public var inputSource: ContentInputSource
    public var primaryKind: RecognizedContentKind
    public var detectedKinds: [RecognizedContentKind]
    public var matches: [ContentFeatureMatch]
    public var confidence: Double
    public var confidenceLevel: ContentConfidenceLevel
    public var reasons: [String]
    public var suggestedActions: [ContentActionSuggestion]
    public var requiresUserConfirmation: Bool
    public var isUncertain: Bool
    public var recommendedTaskGoalHint: String?

    public init(
        inputSource: ContentInputSource,
        primaryKind: RecognizedContentKind,
        detectedKinds: [RecognizedContentKind],
        matches: [ContentFeatureMatch],
        confidence: Double,
        confidenceLevel: ContentConfidenceLevel,
        reasons: [String],
        suggestedActions: [ContentActionSuggestion],
        requiresUserConfirmation: Bool,
        isUncertain: Bool,
        recommendedTaskGoalHint: String? = nil
    ) {
        self.inputSource = inputSource
        self.primaryKind = primaryKind
        self.detectedKinds = detectedKinds
        self.matches = matches
        self.confidence = min(max(confidence, 0.0), 1.0)
        self.confidenceLevel = confidenceLevel
        self.reasons = reasons
        self.suggestedActions = suggestedActions
        self.requiresUserConfirmation = requiresUserConfirmation
        self.isUncertain = isUncertain
        self.recommendedTaskGoalHint = recommendedTaskGoalHint
    }
}
