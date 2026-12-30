import Foundation

/// Abstraction for local or future pluggable content recognition engines.
public protocol ContentRecognizing: Sendable {
    func recognize(_ text: String, source: ContentInputSource) -> ContentRecognitionResult
}

public extension ContentRecognizing {
    func recognize(record: StudyRecord) -> ContentRecognitionResult {
        recognize(record.fullOriginalText, source: ContentInputSource(captureSource: record.source))
    }
}

/// Deterministic, offline, lightweight content recognizer using Foundation-only heuristics.
/// Explicitly avoids external APIs and heavy local ML frameworks.
public struct LocalContentRecognizer: ContentRecognizing, Sendable {
    public init() {}

    private static let englishFunctionWords: Set<String> = [
        "the", "and", "that", "with", "for", "this", "from", "are", "was", "were",
        "have", "has", "will", "would", "can", "could", "should", "into", "about",
        "which", "when", "where", "while", "because", "although", "between", "through",
        "your", "their", "they", "there", "these", "those", "is", "in", "on", "to", "of"
    ]

    private static let mathUnicodeSymbols: [String] = [
        "∑", "∫", "√", "∞", "≈", "≠", "≤", "≥", "±", "π", "θ", "λ", "Δ", "∂", "∀", "∃", "∈", "∉", "∪", "∩", "→", "⇒"
    ]

    private static let latexTokens: [String] = [
        "\\frac", "\\sum", "\\int", "\\sqrt", "\\alpha", "\\beta", "\\gamma", "\\theta", "\\lambda", "\\lim", "\\infty", "\\partial"
    ]

    private static let conceptKeywords: [String] = [
        "定理", "公式", "定义为", "时间复杂度", "空间复杂度", "复杂度", "概率", "导数", "积分", "矩阵", "向量", "算法原理",
        "theorem", "lemma", "corollary", "algorithm", "complexity", "gradient descent", "bayes", "probability", "derivative", "integral"
    ]

    private static let problemDirectives: [String] = [
        "已知", "求", "证明", "计算", "下列", "正确的是", "不正确的是", "简述", "试分析", "填空", "选择题",
        "given", "find", "prove", "calculate", "solve", "evaluate", "which of the following"
    ]

    private static let interrogativeCues: [String] = [
        "为什么", "如何", "怎么", "什么是", "区别", "原理是什么", "能否", "是否", "请问",
        "why ", "how ", "what is ", "what are ", "explain ", "compare ", "difference between"
    ]

    public func recognize(_ text: String, source: ContentInputSource) -> ContentRecognitionResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, containsReadableContent(trimmed) else {
            return makeUncertainResult(
                source: source,
                reason: trimmed.isEmpty ? "输入内容为空" : "仅包含标点或空白字符，缺少可识别语义"
            )
        }

        let urlMatch = evaluateURL(trimmed)
        let codeMatch = evaluateCode(trimmed)
        let formulaMatch = evaluateFormulaOrConcept(trimmed, codeScore: codeMatch?.score ?? 0)
        let questionMatch = evaluateQuestion(trimmed)

        let textForEnglish = prepareTextForEnglishEvaluation(
            trimmed,
            stripCodeSyntax: (codeMatch?.score ?? 0) >= 0.55
        )
        let englishMatch = evaluateEnglishPassage(textForEnglish)

        var candidates = [urlMatch, codeMatch, formulaMatch, questionMatch, englishMatch].compactMap { $0 }
        candidates.sort { lhs, rhs in
            if abs(lhs.score - rhs.score) > 0.0001 {
                return lhs.score > rhs.score
            }
            return tieBreakOrder(lhs.kind) < tieBreakOrder(rhs.kind)
        }

        let activeMatches = candidates.filter { $0.score >= 0.45 }
        if activeMatches.isEmpty {
            return buildFallbackResult(trimmed: trimmed, source: source, weakCandidates: candidates)
        }

        let primary = activeMatches[0]
        let detectedKinds = activeMatches.map(\.kind)
        let topGap = activeMatches.count >= 2 ? (activeMatches[0].score - activeMatches[1].score) : 1.0
        let confidence = primary.score
        let confidenceLevel = Self.confidenceLevel(for: confidence)
        let requiresConfirmation = confidence < 0.65 || topGap < 0.15
        let reasons = activeMatches.flatMap(\.evidence)
        let actions = buildSuggestedActions(
            detectedKinds: detectedKinds,
            text: trimmed,
            requiresConfirmation: requiresConfirmation
        )

        return ContentRecognitionResult(
            inputSource: source,
            primaryKind: primary.kind,
            detectedKinds: detectedKinds,
            matches: activeMatches,
            confidence: confidence,
            confidenceLevel: confidenceLevel,
            reasons: reasons,
            suggestedActions: actions,
            requiresUserConfirmation: requiresConfirmation,
            isUncertain: false,
            recommendedTaskGoalHint: taskGoalHint(for: primary.kind)
        )
    }

    // MARK: - Feature Evaluators

    private func evaluateURL(_ text: String) -> ContentFeatureMatch? {
        let pattern = "(https?://|www\\.)[A-Za-z0-9.-]+\\.[A-Za-z]{2,}(/[^\\s]*)?"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, range: range)
        guard !matches.isEmpty else { return nil }

        let matchedLength = matches.reduce(0) { $0 + $1.range.length }
        let totalLength = max(text.utf16.count, 1)
        let coverage = Double(matchedLength) / Double(totalLength)

        var evidence: [String] = ["检测到 \(matches.count) 个 URL/网址"]
        let score: Double
        if coverage >= 0.70 || matches.count == 1 && text.split(whereSeparator: \.isWhitespace).count <= 2 {
            score = 0.94
            evidence.append("文本主体为链接地址")
        } else {
            score = 0.52
            evidence.append("文本中包含嵌入链接")
        }
        return ContentFeatureMatch(kind: .url, score: score, evidence: evidence)
    }

    private func evaluateCode(_ text: String) -> ContentFeatureMatch? {
        var score = 0.0
        var evidence: [String] = []

        if text.contains("```") {
            score += 0.45
            evidence.append("包含代码块围栏标记")
        }

        let keywordPatterns = [
            "\\bfunc\\s+[A-Za-z_]",
            "\\b(struct|class|enum|protocol|extension)\\s+[A-Za-z_]",
            "\\b(import|from|export|package)\\s+[A-Za-z_]",
            "\\b(def|async\\s+def)\\s+[A-Za-z_]",
            "\\b(let|var|const|val)\\s+[A-Za-z_][A-Za-z0-9_]*\\s*[:=]",
            "\\breturn\\b",
            "\\bSELECT\\b[\\s\\S]+\\bFROM\\b",
            "#include\\s*[<\"][A-Za-z0-9_./]+[>\"]",
            "\\bfn\\s+[A-Za-z_]"
        ]
        let keywordHits = countRegexMatches(patterns: keywordPatterns, in: text)
        if keywordHits > 0 {
            score += min(Double(keywordHits) * 0.22, 0.55)
            evidence.append("命中编程关键字结构（\(keywordHits) 类）")
        }

        let operatorTokens = ["->", "=>", "::", "!=", "===", "==", "&&", "||"]
        let operatorHits = operatorTokens.filter { text.contains($0) }.count
        if operatorHits > 0 {
            score += min(Double(operatorHits) * 0.14, 0.32)
            evidence.append("包含代码运算符或类型符号")
        }

        let hasBraces = text.contains("{") && text.contains("}")
        let semicolonLines = text.components(separatedBy: .newlines).filter { $0.trimmingCharacters(in: .whitespaces).hasSuffix(";") }.count
        if hasBraces || semicolonLines >= 2 {
            score += 0.20
            evidence.append("包含代码块花括号或分号语句")
        }

        let errorPatterns = ["Error:", "Exception", "Traceback \\(most recent call last\\)", "fatal error:"]
        if countRegexMatches(patterns: errorPatterns, in: text) > 0 {
            score += 0.25
            evidence.append("包含程序报错或堆栈特征")
        }

        guard score >= 0.35 else { return nil }
        return ContentFeatureMatch(kind: .code, score: min(score, 0.96), evidence: evidence)
    }

    private func evaluateFormulaOrConcept(_ text: String, codeScore: Double) -> ContentFeatureMatch? {
        var score = 0.0
        var evidence: [String] = []

        let symbolHits = Self.mathUnicodeSymbols.filter { text.contains($0) }.count
        if symbolHits > 0 {
            score += min(Double(symbolHits) * 0.24, 0.55)
            evidence.append("包含数学/逻辑专用符号")
        }

        let latexHits = Self.latexTokens.filter { text.contains($0) }.count
        if latexHits > 0 {
            score += min(Double(latexHits) * 0.30, 0.65)
            evidence.append("包含 LaTeX 数学表达式")
        }

        let formulaPatterns = [
            "[A-Za-z]\\([A-Za-z0-9,|]+\\)\\s*=",
            "[A-Za-z0-9]+\\^[0-9A-Za-z{}]+",
            "\\bO\\([^)]+\\)"
        ]
        let formulaHits = countRegexMatches(patterns: formulaPatterns, in: text)
        if formulaHits > 0 {
            score += min(Double(formulaHits) * 0.28, 0.55)
            evidence.append("包含函数、幂次或复杂度表达式")
        }

        let lower = text.lowercased()
        let conceptHits = Self.conceptKeywords.filter { lower.contains($0.lowercased()) }.count
        if conceptHits > 0 {
            let boost = codeScore >= 0.70 ? 0.18 : 0.30
            score += min(Double(conceptHits) * boost, 0.52)
            evidence.append("包含学科公式或专业概念表述")
        }

        // Plain code assignments without explicit math/complexity signals should not trigger formula.
        if codeScore >= 0.70 && symbolHits == 0 && latexHits == 0 && formulaHits == 0 {
            return nil
        }

        guard score >= 0.35 else { return nil }
        return ContentFeatureMatch(kind: .formulaOrConcept, score: min(score, 0.94), evidence: evidence)
    }

    private func evaluateQuestion(_ text: String) -> ContentFeatureMatch? {
        var score = 0.0
        var evidence: [String] = []
        let lower = text.lowercased()

        let directiveHits = Self.problemDirectives.filter { lower.contains($0.lowercased()) }.count
        if directiveHits > 0 {
            score += min(Double(directiveHits) * 0.28, 0.58)
            evidence.append("包含题目指令词")
        }

        let choicePattern = "(?m)^\\s*[A-D][\\.、\\)]\\s+"
        let choiceHits = countRegexMatches(patterns: [choicePattern], in: text)
        if choiceHits > 0 {
            score += 0.45
            evidence.append("包含选择题选项结构")
        }

        let interrogativeHits = Self.interrogativeCues.filter { lower.contains($0.lowercased()) }.count
        if interrogativeHits > 0 {
            score += min(Double(interrogativeHits) * 0.26, 0.48)
            evidence.append("包含明确疑问词或求解意图")
        }

        let hasQuestionMark = text.contains("?") || text.contains("？")
        let wordOrCharCount = text.split(whereSeparator: \.isWhitespace).count
        if hasQuestionMark {
            if directiveHits > 0 || choiceHits > 0 || interrogativeHits > 0 || (text.count >= 18 && wordOrCharCount >= 4) {
                score += 0.24
                evidence.append("包含完整问句结构")
            } else {
                // Guardrail: bare "?" or short casual question ("真的吗？", "OK?") must not become a study problem.
                score = min(score + 0.18, 0.25)
                evidence.append("仅检测到问号，语义信息不足以判定为题目")
            }
        }

        guard score >= 0.18 else { return nil }
        return ContentFeatureMatch(kind: .questionOrProblem, score: min(score, 0.95), evidence: evidence)
    }

    private func evaluateEnglishPassage(_ text: String) -> ContentFeatureMatch? {
        let cleaned = removeURLs(from: text)
        let words = extractEnglishWords(from: cleaned)
        guard words.count >= 5 else { return nil }

        let functionWordHits = words.filter { Self.englishFunctionWords.contains($0.lowercased()) }.count
        let nonWhitespaceChars = cleaned.filter { !$0.isWhitespace }
        guard !nonWhitespaceChars.isEmpty else { return nil }

        let asciiLetterCount = nonWhitespaceChars.filter { $0.isASCII && $0.isLetter }.count
        let latinRatio = Double(asciiLetterCount) / Double(nonWhitespaceChars.count)

        // Guardrail: short labels or mixed product names must not trigger English passage.
        guard latinRatio >= 0.48 else { return nil }
        guard functionWordHits >= 1 || words.count >= 8 else { return nil }

        var score = 0.48
        var evidence: [String] = ["检测到 \(words.count) 个英文词且英文字符占比较高"]

        if words.count >= 12 {
            score += 0.18
            evidence.append("具备连续英文句子或段落长度")
        }
        if functionWordHits >= 3 {
            score += 0.18
            evidence.append("包含典型英文语法虚词结构")
        }
        if cleaned.contains(".") || cleaned.contains(",") {
            score += 0.08
        }

        return ContentFeatureMatch(kind: .englishPassage, score: min(score, 0.95), evidence: evidence)
    }

    // MARK: - Helpers

    private func buildFallbackResult(
        trimmed: String,
        source: ContentInputSource,
        weakCandidates: [ContentFeatureMatch]
    ) -> ContentRecognitionResult {
        let hasBareQuestionMark = trimmed.contains("?") || trimmed.contains("？")
        let isTooShort = trimmed.count < 8 || (hasBareQuestionMark && trimmed.count < 14)

        if isTooShort {
            let reason = weakCandidates.first?.evidence.first ?? "文本过短或特征不足，无法可靠判断类型"
            return makeUncertainResult(source: source, reason: reason, matches: weakCandidates)
        }

        let match = ContentFeatureMatch(
            kind: .generalText,
            score: 0.62,
            evidence: ["未命中特定专业结构，按通用可读文本处理"]
        )
        let actions = buildSuggestedActions(detectedKinds: [.generalText], text: trimmed, requiresConfirmation: false)
        return ContentRecognitionResult(
            inputSource: source,
            primaryKind: .generalText,
            detectedKinds: [.generalText],
            matches: [match],
            confidence: 0.62,
            confidenceLevel: .medium,
            reasons: match.evidence,
            suggestedActions: actions,
            requiresUserConfirmation: false,
            isUncertain: false,
            recommendedTaskGoalHint: taskGoalHint(for: .generalText)
        )
    }

    private func makeUncertainResult(
        source: ContentInputSource,
        reason: String,
        matches: [ContentFeatureMatch] = []
    ) -> ContentRecognitionResult {
        let actions = [
            ContentActionSuggestion(kind: .askAI, relatedKind: .uncertain, priority: 1, requiresConfirmation: true),
            ContentActionSuggestion(kind: .saveToLibrary, relatedKind: .uncertain, priority: 2, requiresConfirmation: true)
        ]
        return ContentRecognitionResult(
            inputSource: source,
            primaryKind: .uncertain,
            detectedKinds: [.uncertain],
            matches: matches,
            confidence: matches.first?.score ?? 0.15,
            confidenceLevel: .low,
            reasons: [reason],
            suggestedActions: actions,
            requiresUserConfirmation: true,
            isUncertain: true,
            recommendedTaskGoalHint: nil
        )
    }

    private func buildSuggestedActions(
        detectedKinds: [RecognizedContentKind],
        text: String,
        requiresConfirmation: Bool
    ) -> [ContentActionSuggestion] {
        var result: [ContentActionSuggestion] = []
        var seen: Set<SuggestedActionKind> = []
        var priority = 1

        for (index, kind) in detectedKinds.enumerated() {
            let kindsForCategory = actionKinds(for: kind, text: text)
            let limit = index == 0 ? kindsForCategory.count : 1
            for actionKind in kindsForCategory.prefix(limit) where !seen.contains(actionKind) {
                seen.insert(actionKind)
                result.append(
                    ContentActionSuggestion(
                        kind: actionKind,
                        relatedKind: kind,
                        priority: priority,
                        requiresConfirmation: requiresConfirmation
                    )
                )
                priority += 1
            }
        }
        return result
    }

    private func actionKinds(for kind: RecognizedContentKind, text: String) -> [SuggestedActionKind] {
        switch kind {
        case .englishPassage:
            return [.translate, .explainVocabulary, .summarize]
        case .code:
            let hasErrorCue = text.localizedCaseInsensitiveContains("error") || text.localizedCaseInsensitiveContains("exception")
            return hasErrorCue
                ? [.analyzeError, .explainCode, .checkCodeIssues]
                : [.explainCode, .checkCodeIssues, .analyzeError]
        case .questionOrProblem:
            return [.solveStrategy, .detailedExplanation, .guidedLearning]
        case .formulaOrConcept:
            return [.explainConcept, .analyzeFormula, .giveExamples]
        case .url:
            return [.analyzeLink, .saveLink]
        case .generalText:
            return [.summarize, .askAI, .saveToLibrary]
        case .uncertain:
            return [.askAI, .saveToLibrary]
        }
    }

    private func taskGoalHint(for kind: RecognizedContentKind) -> String? {
        switch kind {
        case .englishPassage: return "理解英文段落含义并积累核心表达"
        case .code: return "理解代码逻辑并排查潜在问题"
        case .questionOrProblem: return "梳理题目思路并掌握对应解法"
        case .formulaOrConcept: return "理解核心概念与公式适用条件"
        case .url: return "整理链接主题并判断是否需要归档"
        case .generalText: return "提炼文本要点并按需提问"
        case .uncertain: return nil
        }
    }

    private func prepareTextForEnglishEvaluation(_ text: String, stripCodeSyntax: Bool) -> String {
        guard stripCodeSyntax else { return text }
        var stripped = text
        let patterns = [
            "```[\\s\\S]*?```",
            "//.*",
            "/\\*[\\s\\S]*?\\*/",
            "(?m)#.*",
            "\"([^\"\\\\]|\\\\.)*\"",
            "'([^'\\\\]|\\\\.)*'"
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(stripped.startIndex..<stripped.endIndex, in: stripped)
                stripped = regex.stringByReplacingMatches(in: stripped, range: range, withTemplate: " ")
            }
        }

        // Exclude remaining lines that are clearly code statements/identifiers rather than English prose.
        let codeLineIndicators = [
            "func ", "struct ", "class ", "enum ", "protocol ", "extension ",
            "import ", "def ", "let ", "var ", "const ", "val ", "return ", "guard ",
            "->", "=>", "::", "{", "}", "==", "!=", "&&", "||"
        ]
        let proseLines = stripped
            .components(separatedBy: .newlines)
            .filter { line in
                let trimmedLine = line.trimmingCharacters(in: .whitespaces)
                guard !trimmedLine.isEmpty else { return false }
                if codeLineIndicators.contains(where: { trimmedLine.contains($0) }) {
                    return false
                }
                if trimmedLine.hasSuffix(";") {
                    return false
                }
                return true
            }
        return proseLines.joined(separator: " ")
    }

    private func removeURLs(from text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "(https?://|www\\.)[^\\s]+", options: [.caseInsensitive]) else {
            return text
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: " ")
    }

    private func extractEnglishWords(from text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "\\b[A-Za-z]{2,}(?:-[A-Za-z]+)*\\b") else {
            return []
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, range: nsRange).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            return String(text[range])
        }
    }

    private func countRegexMatches(patterns: [String], in text: String) -> Int {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var hits = 0
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               regex.firstMatch(in: text, range: range) != nil {
                hits += 1
            }
        }
        return hits
    }

    private func containsReadableContent(_ text: String) -> Bool {
        text.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) }
    }

    private func tieBreakOrder(_ kind: RecognizedContentKind) -> Int {
        switch kind {
        case .code: return 0
        case .formulaOrConcept: return 1
        case .questionOrProblem: return 2
        case .url: return 3
        case .englishPassage: return 4
        case .generalText: return 5
        case .uncertain: return 6
        }
    }

    private static func confidenceLevel(for score: Double) -> ContentConfidenceLevel {
        if score >= 0.78 { return .high }
        if score >= 0.50 { return .medium }
        return .low
    }
}
