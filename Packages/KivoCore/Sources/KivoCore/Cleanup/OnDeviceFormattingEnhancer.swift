import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// On-device Apple Intelligence formatter & meeting summarizer using FoundationModels when available,
/// with automatic deterministic fallback so Kivo always stays 100% on-device and offline-ready.
public actor OnDeviceFormattingEnhancer {
    private let synthesizer = MeetingNotesSynthesizer()

    public init() {}

    public nonisolated var isFoundationModelAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            return SystemLanguageModel.default.isAvailable
        }
        #endif
        return false
    }

    public func polish(
        cleanedText: String,
        mode: DictationMode,
        enabled: Bool
    ) async -> String {
        guard enabled,
              mode == .email || mode == .notes || mode == .code,
              cleanedText.count >= 16 else {
            return cleanedText
        }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), SystemLanguageModel.default.isAvailable {
            do {
                let instruction: String
                switch mode {
                case .email:
                    instruction = "Format the dictated message as a concise, natural email without adding new facts. Return only the email text."
                case .notes:
                    instruction = "Format the dictated text into crisp markdown bullet notes without adding new facts. Return only the bullets."
                case .code:
                    instruction = "Convert the dictated programming phrase into clean source code syntax only. Do not include markdown fences or explanations."
                default:
                    return cleanedText
                }
                let session = LanguageModelSession(instructions: instruction)
                let response = try await session.respond(to: cleanedText)
                let candidate = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                if !candidate.isEmpty {
                    return candidate
                }
            } catch {
                return cleanedText
            }
        }
        #endif

        return cleanedText
    }

    public func synthesizeMeeting(
        segments: [MeetingSegment],
        useOnDeviceIntelligence: Bool
    ) async -> MeetingNotesSynthesizer.Breakdown {
        let baseline = synthesizer.synthesize(segments: segments)
        guard useOnDeviceIntelligence else { return baseline }

        let fullTranscript = segments.map { "[\($0.formattedTimestamp)] \($0.text)" }.joined(separator: "\n")
        guard fullTranscript.count >= 40 else { return baseline }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), SystemLanguageModel.default.isAvailable {
            do {
                let instructions = """
                You summarize meeting transcripts completely on-device.
                Respond strictly in this plain-text format:
                TITLE: <short 3-6 word meeting title>
                SUMMARY: <2 concise sentences>
                DECISIONS:
                - <decision>
                ACTIONS:
                - <action item>
                Do not invent facts not present in the transcript.
                """
                let session = LanguageModelSession(instructions: instructions)
                let response = try await session.respond(to: String(fullTranscript.prefix(4000)))
                if let parsed = parseStructuredSummary(response.content, fallback: baseline) {
                    return parsed
                }
            } catch {
                return baseline
            }
        }
        #endif

        return baseline
    }

    private func parseStructuredSummary(
        _ raw: String,
        fallback: MeetingNotesSynthesizer.Breakdown
    ) -> MeetingNotesSynthesizer.Breakdown? {
        var title = fallback.title
        var summary = ""
        var decisions: [String] = []
        var actions: [MeetingActionItem] = []

        enum Section { case none, decisions, actions }
        var section: Section = .none

        for line in raw.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            if trimmed.uppercased().hasPrefix("TITLE:") {
                let value = trimmed.dropFirst(6).trimmingCharacters(in: .whitespaces)
                if !value.isEmpty { title = value }
                section = .none
            } else if trimmed.uppercased().hasPrefix("SUMMARY:") {
                summary = trimmed.dropFirst(8).trimmingCharacters(in: .whitespaces)
                section = .none
            } else if trimmed.uppercased().hasPrefix("DECISIONS:") {
                section = .decisions
            } else if trimmed.uppercased().hasPrefix("ACTIONS:") {
                section = .actions
            } else if trimmed.hasPrefix("-") || trimmed.hasPrefix("•") {
                let item = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                guard !item.isEmpty else { continue }
                switch section {
                case .decisions: decisions.append(item)
                case .actions: actions.append(MeetingActionItem(text: item))
                case .none: break
                }
            }
        }

        if summary.isEmpty { summary = fallback.summary }
        return MeetingNotesSynthesizer.Breakdown(
            title: title,
            summary: summary,
            decisions: decisions.isEmpty ? fallback.decisions : decisions,
            actionItems: actions.isEmpty ? fallback.actionItems : actions
        )
    }
}
