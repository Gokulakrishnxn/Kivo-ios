import Foundation
import Testing
@testable import KivoCore

@Suite("TextCleanupEngine")
struct TextCleanupEngineTests {
    let engine = TextCleanupEngine()

    @Test("Removes fillers and stutters in Standard mode")
    func removesFillersAndStutters() {
        let result = engine.clean(
            rawTranscript: "um can you send me the the notes after the meeting",
            mode: .standard
        )
        #expect(result.cleanedText == "Can you send me the notes after the meeting.")
        #expect(result.fillersRemoved >= 1)
        #expect(result.stuttersCollapsed == 1)
    }

    @Test("Removes stretched and hyphenated fillers along with stray punctuation")
    func removesStretchedAndHyphenatedFillers() {
        let result = engine.clean(
            rawTranscript: "umm, mm-hmm, the report is ready",
            mode: .standard
        )
        #expect(result.cleanedText == "The report is ready.")
    }

    @Test("Lone filler clip inserts nothing and never a bare period")
    func loneFillerReturnsEmpty() {
        #expect(engine.clean(rawTranscript: "Okay.", mode: .standard).cleanedText.isEmpty)
        #expect(engine.clean(rawTranscript: "Mm", mode: .standard).cleanedText.isEmpty)
        #expect(engine.clean(rawTranscript: "umm...", mode: .standard).cleanedText.isEmpty)
    }

    @Test("Preserves 'I would rather go' while resolving comma-delimited corrections")
    func delimitedSelfCorrectionPreservesNormalSpeech() {
        let preserved = engine.clean(
            rawTranscript: "i would rather go tomorrow",
            mode: .standard
        )
        #expect(preserved.cleanedText == "I would rather go tomorrow.")

        let corrected = engine.clean(
            rawTranscript: "send it Monday, sorry, Tuesday",
            mode: .standard
        )
        #expect(corrected.cleanedText == "Send it Tuesday.")

        let dashCorrected = engine.clean(
            rawTranscript: "book it for two — rather, three",
            mode: .standard
        )
        #expect(dashCorrected.cleanedText == "Book it for three.")
    }

    @Test("Applies custom vocabulary replacements accurately")
    func customVocabularyReplacement() {
        let result = engine.clean(
            rawTranscript: "deploy post gress on kuber netties with gokula krishnan and tori",
            mode: .standard,
            vocabulary: VocabularyEntry.defaultExamples
        )
        #expect(result.cleanedText == "Deploy PostgreSQL on Kubernetes with Gokulakrishnan and Tauri.")
        #expect(result.vocabularyReplacements == 4)
    }

    @Test("Raw mode skips all cleanup and vocabulary rules")
    func rawModeUntouched() {
        let raw = "um the the post gress report"
        let result = engine.clean(
            rawTranscript: raw,
            mode: .raw,
            vocabulary: VocabularyEntry.defaultExamples
        )
        #expect(result.cleanedText == raw)
    }

    @Test("Message, Email, Notes, and Code modes format distinctly")
    func formattingModes() {
        let msg = engine.clean(rawTranscript: "um can you send me the notes", mode: .message)
        #expect(msg.cleanedText == "Can you send me the notes")

        let email = engine.clean(
            rawTranscript: "hi Maya can we review the launch plan tomorrow thanks Alex",
            mode: .email
        )
        #expect(email.cleanedText.contains("Hi Maya,\n\n"))
        #expect(email.cleanedText.contains("\n\nThanks,\nAlex"))

        let notes = engine.clean(
            rawTranscript: "first finalize the budget second review the iOS keyboard third ship the build",
            mode: .notes
        )
        #expect(notes.cleanedText.contains("- Finalize the budget"))
        #expect(notes.cleanedText.contains("- Review the iOS keyboard"))

        let code = engine.clean(
            rawTranscript: "snake case user id equals fetch open paren x close paren",
            mode: .code
        )
        #expect(code.cleanedText == "user_id = fetch(x)")
    }

    @Test("MeetingNotesSynthesizer extracts summary, decisions, and action items")
    func meetingSynthesizerExtractsSections() {
        let segments = [
            MeetingSegment(timestampSeconds: 12, text: "We agreed to launch the iPhone beta next Thursday."),
            MeetingSegment(timestampSeconds: 45, text: "Maya will send the updated design review checklist before noon.")
        ]
        let breakdown = MeetingNotesSynthesizer().synthesize(segments: segments)
        #expect(!breakdown.summary.isEmpty)
        #expect(breakdown.decisions.count == 1)
        #expect(breakdown.actionItems.count == 1)
    }
}
