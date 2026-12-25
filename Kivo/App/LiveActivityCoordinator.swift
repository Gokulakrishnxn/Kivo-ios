import Foundation
import KivoCore
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

@MainActor
final class LiveActivityCoordinator {
    private var currentActivityID: String?

    func startStandby(kind: String = "Flow Keyboard", mode: DictationMode) {
        #if canImport(ActivityKit) && os(iOS)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = KivoSessionAttributes.ContentState(
            modeTitle: mode.title,
            isListening: false,
            statusText: "Standby · Mic Closed",
            startedAt: Date(),
            audioLevel: 0.1
        )
        if let id = currentActivityID {
            Task { await Self.updateActivity(id: id, state: state) }
            return
        }
        let attributes = KivoSessionAttributes(sessionKind: kind)
        if let created = try? Activity.request(
            attributes: attributes,
            content: ActivityContent(state: state, staleDate: nil),
            pushType: nil
        ) {
            currentActivityID = created.id
        }
        #endif
    }

    func updateListening(mode: DictationMode, audioLevel: Double, isMeeting: Bool = false) {
        #if canImport(ActivityKit) && os(iOS)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = KivoSessionAttributes.ContentState(
            modeTitle: isMeeting ? "Meeting" : mode.title,
            isListening: true,
            statusText: isMeeting ? "Transcribing On-Device" : "Listening · On-Device",
            startedAt: Date(),
            audioLevel: audioLevel
        )
        if let id = currentActivityID {
            Task { await Self.updateActivity(id: id, state: state) }
        } else {
            let attributes = KivoSessionAttributes(sessionKind: isMeeting ? "Meeting Notes" : "Dictation")
            if let created = try? Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            ) {
                currentActivityID = created.id
            }
        }
        #endif
    }

    func updateProcessing(mode: DictationMode) {
        #if canImport(ActivityKit) && os(iOS)
        guard let id = currentActivityID else { return }
        let state = KivoSessionAttributes.ContentState(
            modeTitle: mode.title,
            isListening: false,
            statusText: "Cleaning Text…",
            startedAt: Date(),
            audioLevel: 0.2
        )
        Task { await Self.updateActivity(id: id, state: state) }
        #endif
    }

    func endAll() {
        #if canImport(ActivityKit) && os(iOS)
        currentActivityID = nil
        let finalState = KivoSessionAttributes.ContentState(
            modeTitle: "Kivo",
            isListening: false,
            statusText: "Session Ended",
            startedAt: Date(),
            audioLevel: 0
        )
        Task { await Self.endAllActivities(finalState: finalState) }
        #endif
    }

    #if canImport(ActivityKit) && os(iOS)
    private nonisolated static func updateActivity(id: String, state: KivoSessionAttributes.ContentState) async {
        for activity in Activity<KivoSessionAttributes>.activities where activity.id == id {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    private nonisolated static func endAllActivities(finalState: KivoSessionAttributes.ContentState) async {
        for activity in Activity<KivoSessionAttributes>.activities {
            await activity.end(ActivityContent(state: finalState, staleDate: nil), dismissalPolicy: .immediate)
        }
    }
    #endif
}
