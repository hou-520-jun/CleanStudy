import Foundation
import NaturalLanguage

/// Configuration for optional external OpenAI-compatible AI endpoint.
/// API key is intentionally NOT stored here; it lives exclusively in KeychainStore.
public struct AIProviderConfig: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var baseURLString: String
    public var model: String

    /// On iPhone, `localhost` points to the phone itself; for a Mac/PC Ollama server on the same Wi-Fi, use its LAN IP.
    public init(
        enabled: Bool = false,
        baseURLString: String = "http://192.168.1.100:11434/v1",
        model: String = "qwen2.5:7b"
    ) {
        self.enabled = enabled
        self.baseURLString = baseURLString
        self.model = model
    }

    public var chatCompletionsURL: URL? {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var components = URLComponents(string: trimmed) else {
            return nil
        }
        var path = components.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        if !path.hasSuffix("/chat/completions") {
            path += "/chat/completions"
        }
        components.path = path
        return components.url
    }
}

public enum PromptBuilder {
    public static func buildStudyPrompt(record: StudyRecord, question: String) -> String {
        buildPortableContextPacket(record: record, question: question)
    }

    /// Builds a self-contained, AI-agnostic context packet separating raw facts,
    /// user-confirmed conclusions, and unverified AI outputs so any external AI can resume seamlessly.
    public static func buildPortableContextPacket(
        record: StudyRecord,
        question: String,
        targetLabel: String? = nil
    ) -> String {
        var sections: [String] = []

        if let targetLabel, !targetLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sections.append("请作为「\(targetLabel)」协助我继续处理以下学习/阅读任务。")
        }

        sections.append("""
        【原始事实（不可篡改基准）】
        \(record.bilingualMarkdown)
        """)

        let trimmedGoal = record.taskGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedGoal.isEmpty {
            sections.append("【当前任务目标】\n\(trimmedGoal)")
        }

        let trimmedSummary = record.confirmedSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSummary.isEmpty {
            sections.append("【用户已确认的结论与进度】\n\(trimmedSummary)")
        }

        let recentMessages = record.qaMessages.suffix(6)
        if !recentMessages.isEmpty {
            let historyLines = recentMessages.map { msg -> String in
                let roleTag = msg.role == .user ? "用户" : (msg.sourceLabel ?? "AI")
                let trustTag = msg.role == .user ? "原始提问" : (msg.trustLevel == .userConfirmed ? "用户已确认" : "AI生成·待核实")
                return "- [\(roleTag) | \(trustTag)] \(msg.content)"
            }
            sections.append("【历史交流记录（请区分已确认信息与待核实 AI 回答）】\n" + historyLines.joined(separator: "\n"))
        }

        let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedQuestion.isEmpty {
            sections.append("【本次问题】\n\(trimmedQuestion)")
        }

        sections.append("请基于以上原始事实与已确认结论用简洁清晰的中文回答；如指出之前待核实 AI 回答中的偏差，请明确说明。")
        return sections.joined(separator: "\n\n")
    }
}

public protocol AIAssistantServiceProtocol: Sendable {
    func answer(question: String, record: StudyRecord) async throws -> String
}

/// Deterministic, offline NLP text analyzer powered by Apple NaturalLanguage.
/// Explicitly NOT an AI chatbot; used for local sentence splitting and content-word POS extraction.
public final class LocalTextAnalyzer: @unchecked Sendable {
    public init() {}

    public func extractSentences(from text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = trimmed
        var result: [String] = []
        tokenizer.enumerateTokens(in: trimmed.startIndex..<trimmed.endIndex) { range, _ in
            let sentence = String(trimmed[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !sentence.isEmpty {
                result.append(sentence)
            }
            return true
        }
        return result.isEmpty ? [trimmed] : result
    }

    private static let closedClassStopWords: Set<String> = [
        // Determiners, pronouns, demonstratives
        "the", "that", "this", "these", "those", "them", "they", "their", "theirs",
        "your", "yours", "ours", "hers", "himself", "herself", "itself", "themselves",
        "someone", "somebody", "something", "anyone", "anybody", "anything",
        "everyone", "everybody", "everything", "nothing", "nobody", "none",
        "some", "such", "each", "every", "either", "neither", "both", "many", "much",
        "more", "most", "other", "another", "same", "what", "which", "whom", "whose",
        // Prepositions & conjunctions
        "with", "from", "into", "onto", "upon", "about", "above", "across", "after",
        "against", "along", "among", "around", "before", "behind", "below", "beneath",
        "beside", "between", "beyond", "during", "except", "inside", "outside",
        "through", "throughout", "toward", "towards", "under", "underneath", "until",
        "without", "within", "than", "then", "because", "although", "though", "unless",
        "while", "whereas", "since", "whether", "when", "where", "whenever", "wherever",
        // Auxiliaries, modals & high-frequency structural words
        "have", "having", "will", "would", "could", "should", "shall", "might", "must",
        "were", "been", "being", "does", "doing", "done", "there", "here",
        "only", "also", "very", "just", "even", "still", "already", "always", "never",
        "often", "sometimes", "usually", "really", "quite", "rather", "almost", "enough"
    ]

    public func extractVocabulary(from text: String) -> [(word: String, pos: String, snippet: String)] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let sentences = extractSentences(from: trimmed)
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = trimmed
        tagger.setLanguage(.english, range: trimmed.startIndex..<trimmed.endIndex)

        var seen: Set<String> = []
        var items: [(String, String, String)] = []

        let options: NLTagger.Options = [.omitWhitespace, .omitPunctuation, .omitOther]
        tagger.enumerateTags(in: trimmed.startIndex..<trimmed.endIndex, unit: .word, scheme: .lexicalClass, options: options) { tag, range in
            let token = String(trimmed[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = token.lowercased()
            guard token.count >= 4,
                  !Self.closedClassStopWords.contains(lower),
                  lower.range(of: #"^[a-z]+(?:-[a-z]+)*$"#, options: .regularExpression) != nil,
                  !seen.contains(lower) else {
                return true
            }

            let posLabel: String
            switch tag {
            case .noun: posLabel = "名词"
            case .verb: posLabel = "动词"
            case .adjective: posLabel = "形容词"
            case .adverb: posLabel = "副词"
            default: return true
            }

            let snippet = makeSnippet(for: token, in: sentences)
            seen.insert(lower)
            items.append((token, posLabel, snippet))
            return items.count < 8
        }

        // Fallback when iOS Simulator or devices lack downloaded MobileAsset POS models
        // and NLTagger yields only generic tags (e.g., .otherWord).
        if items.isEmpty {
            let tokenizer = NLTokenizer(unit: .word)
            tokenizer.string = trimmed
            tokenizer.setLanguage(.english)
            tokenizer.enumerateTokens(in: trimmed.startIndex..<trimmed.endIndex) { range, _ in
                let token = String(trimmed[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                let lower = token.lowercased()
                guard token.count >= 4,
                      !Self.closedClassStopWords.contains(lower),
                      lower.range(of: #"^[a-z]+(?:-[a-z]+)*$"#, options: .regularExpression) != nil,
                      !seen.contains(lower) else {
                    return true
                }

                let snippet = makeSnippet(for: token, in: sentences)
                seen.insert(lower)
                items.append((token, "候选实词", snippet))
                return items.count < 8
            }
        }

        return items
    }

    private func makeSnippet(for token: String, in sentences: [String]) -> String {
        let context = sentences.first { $0.localizedCaseInsensitiveContains(token) } ?? ""
        return context.count > 70 ? String(context.prefix(70)) + "..." : context
    }

    public func formatLocalReport(for record: StudyRecord) -> String {
        let original = record.fullOriginalText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !original.isEmpty else {
            return "当前没有可分析的英文文本，请先截屏或导入一段英文内容。"
        }

        let sentences = extractSentences(from: original)
        let keywords = extractVocabulary(from: original)

        var lines: [String] = [
            "【本地词句结构分析（非 AI 对话）】",
            "• 段落与句数：共 \(record.segments.count) 段、\(sentences.count) 句。"
        ]

        if keywords.isEmpty {
            lines.append("• 实词提取：暂未提取到长度 ≥ 4 的英文实词。")
        } else {
            lines.append("• 实词与词性标注（Apple NaturalLanguage）：")
            for (index, item) in keywords.enumerated() {
                lines.append("  \(index + 1). \(item.word)（\(item.pos)）" + (item.snippet.isEmpty ? "" : "\n     语境：\(item.snippet)"))
            }
        }

        lines.append("说明：本结果仅由系统分词与词性标注生成，不提供 AI 语义推理、音标或词典释义；如需 AI 解答，请复制 Prompt 转发给外部 AI，或在配置中启用大模型接口。")
        return lines.joined(separator: "\n")
    }
}

public enum AIAssistantError: LocalizedError, Sendable {
    case missingEndpoint
    case invalidResponse(String)

    public var errorDescription: String? {
        switch self {
        case .missingEndpoint:
            return "未配置有效的 OpenAI 兼容接口地址。"
        case .invalidResponse(let detail):
            return "AI 接口响应异常：\(detail)"
        }
    }
}

/// Optional OpenAI-compatible AI assistant (supports keyless local Ollama or user-provided endpoint).
public final class OpenAICompatibleAIAssistant: AIAssistantServiceProtocol, @unchecked Sendable {
    private let config: AIProviderConfig
    private let apiKey: String?
    private let urlSession: URLSession

    public init(config: AIProviderConfig, apiKey: String?, urlSession: URLSession = .shared) {
        self.config = config
        self.apiKey = apiKey
        self.urlSession = urlSession
    }

    public func answer(question: String, record: StudyRecord) async throws -> String {
        guard let url = config.chatCompletionsURL else {
            throw AIAssistantError.missingEndpoint
        }

        let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        var historyMessages = record.qaMessages
        if let last = historyMessages.last,
           last.role == .user,
           last.content.trimmingCharacters(in: .whitespacesAndNewlines) == trimmedQuestion {
            historyMessages.removeLast()
        }

        var contextIntro = "以下是我正在学习的英文内容（附带中文对照，属原始事实）：\n\n---\n\(record.bilingualMarkdown)\n---"
        let trimmedGoal = record.taskGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedGoal.isEmpty {
            contextIntro += "\n\n当前任务目标：\(trimmedGoal)"
        }
        let trimmedSummary = record.confirmedSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSummary.isEmpty {
            contextIntro += "\n\n用户已确认的结论：\(trimmedSummary)"
        }

        var messages: [[String: String]] = [
            ["role": "system", "content": "你是 CleanStudy（净学）英语学习助手，擅长用简洁清晰的中文解答英文阅读问题。"],
            ["role": "user", "content": contextIntro],
            ["role": "assistant", "content": "好的，我已经了解这段学习内容与任务背景，请随时提问。"]
        ]

        for prior in historyMessages.suffix(8) {
            messages.append([
                "role": prior.role == .user ? "user" : "assistant",
                "content": prior.content
            ])
        }

        messages.append([
            "role": "user",
            "content": "我的问题：\(trimmedQuestion)\n\n请用清晰、简洁的中文回答；如涉及重点词汇或语法，请结合上下文说明。"
        ])

        let payload: [String: Any] = [
            "model": config.model,
            "temperature": 0.4,
            "messages": messages
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey, !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIAssistantError.invalidResponse("无效网络响应")
        }
        guard (200...299).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw AIAssistantError.invalidResponse(text)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AIAssistantError.invalidResponse("响应中缺少 choices[0].message.content")
        }

        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
