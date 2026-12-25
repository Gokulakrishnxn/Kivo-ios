import Foundation

public struct CleanupResult: Equatable, Sendable {
    public let rawText: String
    public let cleanedText: String
    public let fillersRemoved: Int
    public let stuttersCollapsed: Int
    public let vocabularyReplacements: Int

    public init(
        rawText: String,
        cleanedText: String,
        fillersRemoved: Int = 0,
        stuttersCollapsed: Int = 0,
        vocabularyReplacements: Int = 0
    ) {
        self.rawText = rawText
        self.cleanedText = cleanedText
        self.fillersRemoved = fillersRemoved
        self.stuttersCollapsed = stuttersCollapsed
        self.vocabularyReplacements = vocabularyReplacements
    }
}

public struct TextCleanupEngine: Sendable {
    public init() {}

    public func clean(
        rawTranscript: String,
        mode: DictationMode,
        vocabulary: [VocabularyEntry] = [],
        preferences: CleanupPreferences = CleanupPreferences()
    ) -> CleanupResult {
        let trimmed = rawTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return CleanupResult(rawText: rawTranscript, cleanedText: "")
        }

        // Raw mode skips all cleanup and vocabulary rules verbatim.
        if mode == .raw {
            return CleanupResult(rawText: rawTranscript, cleanedText: trimmed)
        }

        var working = normalizeWhitespace(trimmed)
        var fillersRemoved = 0
        var stuttersCollapsed = 0
        var vocabularyReplacements = 0

        // 1. Lone filler / noise guard (never insert a stray bare period or "Okay."/"Mm")
        if preferences.removeFillers && isLoneFillerClip(working) {
            return CleanupResult(rawText: rawTranscript, cleanedText: "", fillersRemoved: 1)
        }

        // 2. Stretched & hyphenated filler removal (um, umm, uh, mm-hmm, uh-huh, er, ah)
        if preferences.removeFillers {
            let (stripped, count) = stripFillers(working)
            working = stripped
            fillersRemoved += count
        }

        // 3. Delimited self-corrections ("sorry", "rather", "I mean" ONLY when set off by commas or dashes)
        if preferences.resolveSelfCorrections {
            working = resolveDelimitedCorrections(working)
        }

        // 4. Stutter collapse ("the the", "can can")
        if preferences.collapseStutters {
            let (deduped, count) = collapseStutters(working)
            working = deduped
            stuttersCollapsed += count
        }

        // 5. Custom vocabulary replacements ("kuber netties" -> "Kubernetes")
        if preferences.applyCustomVocabulary && !vocabulary.isEmpty {
            let (replaced, count) = applyVocabulary(working, vocabulary: vocabulary)
            working = replaced
            vocabularyReplacements += count
        }

        working = tidyPunctuationAndSpacing(working)
        guard !working.isEmpty, !isPunctuationOnly(working) else {
            return CleanupResult(
                rawText: rawTranscript,
                cleanedText: "",
                fillersRemoved: fillersRemoved,
                stuttersCollapsed: stuttersCollapsed,
                vocabularyReplacements: vocabularyReplacements
            )
        }

        // 6. Mode-specific formatting
        let formatted = format(working, mode: mode)
        return CleanupResult(
            rawText: rawTranscript,
            cleanedText: formatted,
            fillersRemoved: fillersRemoved,
            stuttersCollapsed: stuttersCollapsed,
            vocabularyReplacements: vocabularyReplacements
        )
    }

    // MARK: - Stage 1: Lone Filler Guard

    private func isLoneFillerClip(_ text: String) -> Bool {
        let stripped = text
            .lowercased()
            .replacingOccurrences(of: #"[^\p{L}\p{N}\s-]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stripped.isEmpty else { return true }

        let tokens = stripped.split(whereSeparator: \.isWhitespace).map(String.init)
        guard tokens.count <= 2 else { return false }

        let loneFillerRegex = #"^(?:u+m+|u+h+|h+m+|m+m+|e+r+|a+h+|mm-?h+m+|uh-?h+u+h*|mhm|okay|ok|yeah|yep)$"#
        return tokens.allSatisfy { token in
            token.range(of: loneFillerRegex, options: .regularExpression) != nil
        }
    }

    // MARK: - Stage 2: Stretched & Hyphenated Filler Removal

    private func stripFillers(_ text: String) -> (String, Int) {
        let pattern = #"(?i)(?:^|(?<=[\s,;:—–\-(]))(?:mm-?h+m+|uh-?h+u+h*|mhm|u+m+|u+h+|e+r+m*|a+h+|h+m+)(?:[,;:\s]*)(?=$|[\s.,!?;:—–\-)])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return (text, 0)
        }
        let nsRange = NSRange(text.startIndex..., in: text)
        let matches = regex.numberOfMatches(in: text, range: nsRange)
        let result = regex.stringByReplacingMatches(in: text, range: nsRange, withTemplate: " ")
        return (normalizeWhitespace(result), matches)
    }

    // MARK: - Stage 3: Comma/Dash-Delimited Self-Corrections

    private func resolveDelimitedCorrections(_ text: String) -> String {
        // Matches "<prevWord>, sorry, <newWord>" or "<prevWord> — rather, <newWord>" or "<prevWord>, I mean, <newWord>"
        // Strictly requires punctuation delimiter so phrases like "I would rather go" are NEVER altered.
        let pattern = #"(?i)\b([A-Za-z0-9'’-]+)\s*(?:,|—|–|--)\s*(?:sorry|rather|i mean|actually)\s*(?:,|—|–|--)\s*([A-Za-z0-9'’-]+)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return text
        }
        var current = text
        for _ in 0..<4 {
            let range = NSRange(current.startIndex..., in: current)
            let updated = regex.stringByReplacingMatches(in: current, range: range, withTemplate: "$2")
            if updated == current { break }
            current = updated
        }
        return current
    }

    // MARK: - Stage 4: Stutter Deduplication

    private func collapseStutters(_ text: String) -> (String, Int) {
        let pattern = #"(?i)\b([A-Za-z'’]+)(?:\s+\1)+\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return (text, 0)
        }
        let range = NSRange(text.startIndex..., in: text)
        let count = regex.numberOfMatches(in: text, range: range)
        let result = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "$1")
        return (result, count)
    }

    // MARK: - Stage 5: Custom Vocabulary

    private func applyVocabulary(_ text: String, vocabulary: [VocabularyEntry]) -> (String, Int) {
        let sorted = vocabulary
            .filter { !$0.spokenPhrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.spokenPhrase.count > $1.spokenPhrase.count }

        var working = text
        var totalReplacements = 0

        for entry in sorted {
            let tokens = entry.spokenPhrase
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .split(whereSeparator: \.isWhitespace)
                .map { NSRegularExpression.escapedPattern(for: String($0)) }
            guard !tokens.isEmpty else { continue }
            let flexibleSpaces = tokens.joined(separator: #"[\s-]+"#)
            let pattern = #"(?i)(?<!\w)"# + flexibleSpaces + #"(?!\w)"#
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(working.startIndex..., in: working)
            let matches = regex.numberOfMatches(in: working, range: range)
            if matches > 0 {
                let template = NSRegularExpression.escapedTemplate(for: entry.replacement)
                working = regex.stringByReplacingMatches(in: working, range: range, withTemplate: template)
                totalReplacements += matches
            }
        }
        return (working, totalReplacements)
    }

    // MARK: - Stage 6: Mode Formatters

    private func format(_ text: String, mode: DictationMode) -> String {
        switch mode {
        case .raw:
            return text
        case .standard:
            return ensureTerminalPunctuation(capitalizeSentences(text))
        case .message:
            let capitalized = capitalizeSentences(text)
            let words = capitalized.split(whereSeparator: \.isWhitespace)
            let sentenceCount = capitalized.filter { ".!?".contains($0) }.count
            if words.count <= 14 && sentenceCount <= 1 && capitalized.hasSuffix(".") {
                return String(capitalized.dropLast())
            }
            return capitalized
        case .email:
            return formatEmail(capitalizeSentences(text))
        case .notes:
            return formatNotes(capitalizeSentences(text))
        case .code:
            return formatCode(text)
        }
    }

    private func formatEmail(_ text: String) -> String {
        var out = ensureTerminalPunctuation(text)
        // Put line breaks after greeting like "Hi Maya," / "Hello Maya Chen,"
        let greetingPattern = #"^(?i:(?:hi|hello|hey|dear))\s+[A-Za-z]+(?:\s+[A-Z][a-z]+)?(?=\s*[,.]?\s+)"#
        if let regex = try? NSRegularExpression(pattern: greetingPattern) {
            let range = NSRange(out.startIndex..., in: out)
            if let match = regex.firstMatch(in: out, range: range),
               let greetingRange = Range(match.range, in: out) {
                let greeting = String(out[greetingRange])
                var remainder = String(out[greetingRange.upperBound...])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if remainder.hasPrefix(",") || remainder.hasPrefix(".") {
                    remainder = String(remainder.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                if !remainder.isEmpty {
                    let rest = capitalizeFirstCharacter(remainder)
                    out = "\(greeting),\n\n\(rest)"
                }
            }
        }
        // Put paragraph break before sign-offs like "Thanks," / "Best,"
        let signOffPattern = #"(?i)\s+(thanks|thank you|best|best regards|cheers|regards),?\s*([A-Za-z]*)\.?$"#
        if let regex = try? NSRegularExpression(pattern: signOffPattern) {
            let range = NSRange(out.startIndex..., in: out)
            if let match = regex.firstMatch(in: out, range: range),
               let fullRange = Range(match.range, in: out),
               let closingRange = Range(match.range(at: 1), in: out) {
                let prefix = String(out[..<fullRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                let closing = capitalizeFirstCharacter(String(out[closingRange]))
                let name: String
                if let nameRange = Range(match.range(at: 2), in: out), !out[nameRange].isEmpty {
                    name = "\n" + capitalizeFirstCharacter(String(out[nameRange]))
                } else {
                    name = ""
                }
                if !prefix.isEmpty {
                    out = "\(ensureTerminalPunctuation(prefix))\n\n\(closing),\(name)"
                }
            }
        }
        return out
    }

    private func formatNotes(_ text: String) -> String {
        let cuePattern = #"(?i)(?:^|\.\s+|\s+)(?:first|second|third|fourth|next|also|finally|bullet|point)\b[:,]?\s*"#
        var pieces: [String] = []
        if let regex = try? NSRegularExpression(pattern: cuePattern),
           regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)) >= 2 {
            let splitMarker = "\n|||\n"
            let replaced = regex.stringByReplacingMatches(
                in: text,
                range: NSRange(text.startIndex..., in: text),
                withTemplate: splitMarker
            )
            pieces = replaced
                .components(separatedBy: splitMarker)
                .map { $0.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,;:"))) }
                .filter { !$0.isEmpty }
        } else {
            pieces = text
                .components(separatedBy: CharacterSet(charactersIn: ".!?"))
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }

        guard !pieces.isEmpty else { return "- \(capitalizeFirstCharacter(text))" }
        return pieces
            .map { "- \(capitalizeFirstCharacter($0))" }
            .joined(separator: "\n")
    }

    private func formatCode(_ text: String) -> String {
        var out = text

        // Apply spoken operator/symbol replacements first so identifier casing stops cleanly at operators.
        let symbolReplacements: [(String, String)] = [
            (#"(?i)\bopen paren(?:thesis)?\b"#, "("),
            (#"(?i)\bclose paren(?:thesis)?\b"#, ")"),
            (#"(?i)\bopen brace\b"#, "{"),
            (#"(?i)\bclose brace\b"#, "}"),
            (#"(?i)\bopen bracket\b"#, "["),
            (#"(?i)\bclose bracket\b"#, "]"),
            (#"(?i)\bdouble equals\b"#, "=="),
            (#"(?i)\bnot equals\b"#, "!="),
            (#"(?i)\bequals\b"#, "="),
            (#"(?i)\barrow\b"#, "->"),
            (#"(?i)\bcolon\b"#, ":"),
            (#"(?i)\bsemicolon\b"#, ";"),
            (#"(?i)\bunderscore\b"#, "_"),
            (#"(?i)\bdot\b"#, ".")
        ]

        for (pattern, symbol) in symbolReplacements {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(out.startIndex..., in: out)
                out = regex.stringByReplacingMatches(in: out, range: range, withTemplate: symbol)
            }
        }

        // Convert spoken "snake case foo bar" -> "foo_bar"
        if let snakeRegex = try? NSRegularExpression(pattern: #"(?i)\bsnake\s+case\s+([a-z0-9]+(?:\s+[a-z0-9]+){1,4})"#) {
            while let match = snakeRegex.firstMatch(in: out, range: NSRange(out.startIndex..., in: out)),
                  let full = Range(match.range, in: out),
                  let wordsRange = Range(match.range(at: 1), in: out) {
                let snake = out[wordsRange]
                    .lowercased()
                    .split(whereSeparator: \.isWhitespace)
                    .joined(separator: "_")
                out.replaceSubrange(full, with: snake)
            }
        }

        // Convert spoken "camel case foo bar" -> "fooBar"
        if let camelRegex = try? NSRegularExpression(pattern: #"(?i)\bcamel\s+case\s+([a-z0-9]+(?:\s+[a-z0-9]+){1,4})"#) {
            while let match = camelRegex.firstMatch(in: out, range: NSRange(out.startIndex..., in: out)),
                  let full = Range(match.range, in: out),
                  let wordsRange = Range(match.range(at: 1), in: out) {
                let parts = out[wordsRange].lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
                let camel = parts.enumerated().map { idx, part in
                    idx == 0 ? part : part.prefix(1).uppercased() + part.dropFirst()
                }.joined()
                out.replaceSubrange(full, with: camel)
            }
        }

        // Tighten spacing around parens/dots/underscores
        out = out
            .replacingOccurrences(of: #"\s*\(\s*"#, with: "(", options: .regularExpression)
            .replacingOccurrences(of: #"\s*\)"#, with: ")", options: .regularExpression)
            .replacingOccurrences(of: #"\s*\.\s*"#, with: ".", options: .regularExpression)
            .replacingOccurrences(of: #"\s*_\s*"#, with: "_", options: .regularExpression)
            .replacingOccurrences(of: #"\s*=\s*"#, with: " = ", options: .regularExpression)
            .replacingOccurrences(of: #"\s*->\s*"#, with: " -> ", options: .regularExpression)

        return normalizeWhitespace(out)
    }

    // MARK: - Helpers

    private func normalizeWhitespace(_ text: String) -> String {
        text
            .replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func tidyPunctuationAndSpacing(_ text: String) -> String {
        var out = text
        out = out.replacingOccurrences(of: #"^\s*[,;:\-—–]+\s*"#, with: "", options: .regularExpression)
        out = out.replacingOccurrences(of: #"\s+([.,!?;:])"#, with: "$1", options: .regularExpression)
        out = out.replacingOccurrences(of: #"([,;:]){2,}"#, with: "$1", options: .regularExpression)
        out = out.replacingOccurrences(of: #",\s*\."#, with: ".", options: .regularExpression)
        return normalizeWhitespace(out)
    }

    private func isPunctuationOnly(_ text: String) -> Bool {
        text.trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines)).isEmpty
    }

    private func capitalizeFirstCharacter(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    private func capitalizeSentences(_ text: String) -> String {
        var out = capitalizeFirstCharacter(text)
        let pattern = #"([.!?]\s+)([a-z])"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let matches = regex.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed()
            for match in matches {
                if let letterRange = Range(match.range(at: 2), in: out) {
                    out.replaceSubrange(letterRange, with: out[letterRange].uppercased())
                }
            }
        }
        // Capitalize standalone "i" / "i'm" / "i'll" / "i've"
        if let iRegex = try? NSRegularExpression(pattern: #"\bi('m|'ll|'ve|'d)?\b"#) {
            let matches = iRegex.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed()
            for match in matches {
                if let r = Range(match.range, in: out) {
                    out.replaceSubrange(r, with: "I" + out[r].dropFirst())
                }
            }
        }
        return out
    }

    private func ensureTerminalPunctuation(_ text: String) -> String {
        guard let last = text.last else { return text }
        if ".!?".contains(last) { return text }
        return text + "."
    }
}

/// Deterministic zero-dependency meeting breakdown synthesizer used immediately and as fallback.
public struct MeetingNotesSynthesizer: Sendable {
    public init() {}

    public struct Breakdown: Equatable, Sendable {
        public let title: String
        public let summary: String
        public let decisions: [String]
        public let actionItems: [MeetingActionItem]

        public init(
            title: String,
            summary: String,
            decisions: [String],
            actionItems: [MeetingActionItem]
        ) {
            self.title = title
            self.summary = summary
            self.decisions = decisions
            self.actionItems = actionItems
        }
    }

    public func synthesize(segments: [MeetingSegment], fallbackDate: Date = Date()) -> Breakdown {
        let joined = segments.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !joined.isEmpty else {
            return Breakdown(
                title: defaultTitle(for: fallbackDate),
                summary: "No speech detected during this session.",
                decisions: [],
                actionItems: []
            )
        }

        let sentences = joined
            .components(separatedBy: CharacterSet(charactersIn: ".!?\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count > 4 }

        let decisionKeywords = ["decided", "agreed", "approved", "ship", "launch", "moving to", "confirmed", "going with"]
        let actionKeywords = ["will ", "need to", "should ", "follow up", "send ", "share ", "prepare ", "schedule ", "action", "todo", "assign"]

        let decisions = sentences.filter { sentence in
            let lower = sentence.lowercased()
            return decisionKeywords.contains { lower.contains($0) }
        }

        let actionItems = sentences.filter { sentence in
            let lower = sentence.lowercased()
            return actionKeywords.contains { lower.contains($0) }
        }.map { MeetingActionItem(text: $0) }

        let summarySentences = Array(sentences.prefix(3))
        let summary = summarySentences.joined(separator: ". ") + (summarySentences.isEmpty ? "" : ".")

        let titleSeed = sentences.first?.split(whereSeparator: \.isWhitespace).prefix(6).joined(separator: " ") ?? ""
        let title = titleSeed.isEmpty ? defaultTitle(for: fallbackDate) : titleSeed

        return Breakdown(
            title: title,
            summary: summary,
            decisions: Array(decisions.prefix(5)),
            actionItems: Array(actionItems.prefix(8))
        )
    }

    private func defaultTitle(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d · h:mm a"
        return "Meeting — \(formatter.string(from: date))"
    }
}
