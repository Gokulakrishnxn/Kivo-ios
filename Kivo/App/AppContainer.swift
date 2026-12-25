import Foundation
import KivoCore
import Observation
import SwiftUI
import UIKit

enum KivoTab: Int, CaseIterable, Identifiable {
    case dictate
    case meetings
    case library
    case settings

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .dictate: return "Dictate"
        case .meetings: return "Meetings"
        case .library: return "History"
        case .settings: return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .dictate: return "waveform"
        case .meetings: return "doc.text.magnifyingglass"
        case .library: return "clock.arrow.circlepath"
        case .settings: return "slider.horizontal.3"
        }
    }
}

@MainActor
@Observable
final class AppContainer {
    // Core services
    let store: EncryptedLocalStore
    let speech: SpeechEngineCoordinator
    let modelManager: CoreMLSpeechModelManager
    let enhancer: OnDeviceFormattingEnhancer
    let bridge: FlowSessionBridge
    let syncService: LocalPeerSyncService
    let subscriptions: SubscriptionManager
    let liveActivity: LiveActivityCoordinator
    private let cleanupEngine = TextCleanupEngine()

    // UI navigation & presentation state
    var selectedTab: KivoTab = .dictate
    var selectedMode: DictationMode = .standard
    var showPaywall: Bool = false
    var showPrivacyLedger: Bool = false
    var showLocalSyncSheet: Bool = false
    var toastMessage: String?

    // Persistent on-device data (30-day max retention for history & meetings)
    var history: [DictationEntry] = []
    var meetings: [MeetingNote] = []
    var vocabulary: [VocabularyEntry] = []
    var preferences: CleanupPreferences = CleanupPreferences()
    var lastPurgeReport: RetentionPurgeReport?

    // Dictate canvas state
    var currentRawText: String = ""
    var currentCleanedText: String = ""
    var previousCleanedText: String?
    var lastEntryID: UUID?

    // Active meeting recording state
    var isRecordingMeeting: Bool = false
    var isFinalizingMeeting: Bool = false
    var activeMeetingStartedAt: Date?
    var activeMeetingSegments: [MeetingSegment] = []
    private var lastCommittedMeetingRawLength: Int = 0
    private var meetingSegmentTimer: Task<Void, Never>?

    private var bridgeObserverToken: UnsafeMutableRawPointer?

    init() {
        let store = EncryptedLocalStore()
        let bridge = FlowSessionBridge()
        self.store = store
        self.bridge = bridge
        self.speech = SpeechEngineCoordinator()
        self.modelManager = CoreMLSpeechModelManager()
        self.enhancer = OnDeviceFormattingEnhancer()
        self.syncService = LocalPeerSyncService()
        self.subscriptions = SubscriptionManager(bridge: bridge)
        self.liveActivity = LiveActivityCoordinator()

        loadAllLocalData()
        configureSyncCallbacks()
        registerFlowKeyboardObservers()

        Task {
            await subscriptions.loadProducts()
            speech.activeEngineTier = subscriptions.activeEngineTier
            syncBridgeState()
        }
    }

    // MARK: - Lifecycle & 30-Day Retention

    func loadAllLocalData() {
        lastPurgeReport = store.purgeExpiredItems()
        preferences = store.loadPreferences()
        history = preferences.saveHistory30Days ? store.loadHistory() : []
        meetings = store.loadMeetings()
        vocabulary = store.loadVocabulary()
        speech.activeEngineTier = subscriptions.activeEngineTier
        if preferences.localSyncEnabled && subscriptions.activePlan.canUseLocalPeerSync {
            syncService.startDiscovery()
        }
    }

    @discardableResult
    func performRetentionPurge() -> RetentionPurgeReport {
        let report = store.purgeExpiredItems()
        lastPurgeReport = report
        if report.totalPurged > 0 {
            history = preferences.saveHistory30Days ? store.loadHistory() : []
            meetings = store.loadMeetings()
        }
        return report
    }

    func completeOnboarding() {
        preferences.hasCompletedOnboarding = true
        persistPreferences()
    }

    func persistPreferences() {
        store.savePreferences(preferences)
        if !preferences.saveHistory30Days {
            history = []
        }
        if preferences.localSyncEnabled && subscriptions.activePlan.canUseLocalPeerSync {
            syncService.startDiscovery()
        } else {
            syncService.stopDiscovery()
        }
        syncBridgeState()
    }

    // MARK: - Mode Selection & Dictation

    func selectMode(_ mode: DictationMode) {
        if mode.requiresProOrHigher && !subscriptions.activePlan.canUseAllFormattingModes {
            showPaywall = true
            return
        }
        selectedMode = mode
        syncBridgeState()

        if !currentRawText.isEmpty && speech.status == .idle {
            Task {
                previousCleanedText = currentCleanedText
                currentCleanedText = await speech.reformat(
                    rawText: currentRawText,
                    to: mode,
                    vocabulary: vocabulary,
                    preferences: preferences
                )
            }
        }
    }

    func toggleInAppDictation() {
        if speech.status == .listening {
            Task { await stopInAppDictation() }
        } else {
            Task { await startInAppDictation() }
        }
    }

    func startInAppDictation() async {
        guard !isRecordingMeeting else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        speech.activeEngineTier = subscriptions.activeEngineTier
        await speech.startDictation(
            mode: selectedMode,
            vocabulary: vocabulary,
            preferences: preferences
        )
        if speech.status == .listening {
            liveActivity.updateListening(mode: selectedMode, audioLevel: 0.45)
        }
    }

    func stopInAppDictation() async {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        liveActivity.updateProcessing(mode: selectedMode)
        guard let entry = await speech.stopAndFinalize() else {
            if !speech.isFlowAudioSessionWarm { liveActivity.endAll() }
            return
        }

        previousCleanedText = currentCleanedText
        currentRawText = entry.rawText
        currentCleanedText = entry.cleanedText
        lastEntryID = entry.id

        if preferences.saveHistory30Days {
            store.appendDictation(entry)
            history = store.loadHistory()
        }
        if preferences.localSyncEnabled && subscriptions.activePlan.canUseLocalPeerSync {
            broadcastLocalSync()
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if speech.isFlowAudioSessionWarm {
            liveActivity.startStandby(mode: selectedMode)
        } else {
            liveActivity.endAll()
        }
    }

    func cancelDictation() {
        speech.cancelDictation()
        if speech.isFlowAudioSessionWarm {
            liveActivity.startStandby(mode: selectedMode)
        } else {
            liveActivity.endAll()
        }
    }

    func undoLastOutput() {
        guard let previous = previousCleanedText else { return }
        currentCleanedText = previous
        previousCleanedText = nil
        if let id = lastEntryID {
            store.deleteDictation(id: id)
            history = store.loadHistory()
            lastEntryID = nil
        }
        showToast("Undid last dictation")
    }

    func copyCurrentText() {
        let text = speech.status == .listening ? speech.liveCleanedTranscript : currentCleanedText
        guard !text.isEmpty else { return }
        UIPasteboard.general.string = text
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        showToast("Copied to clipboard")
    }

    func clearCanvas() {
        previousCleanedText = currentCleanedText
        currentRawText = ""
        currentCleanedText = ""
    }

    // MARK: - Meeting Notes (Plus & Lifetime)

    func startMeetingRecording() async {
        guard subscriptions.activePlan.canUseMeetingNotes else {
            showPaywall = true
            return
        }
        guard !isRecordingMeeting else { return }

        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        isRecordingMeeting = true
        activeMeetingStartedAt = Date()
        activeMeetingSegments = []
        lastCommittedMeetingRawLength = 0
        speech.activeEngineTier = subscriptions.activeEngineTier

        await speech.startDictation(
            mode: .standard,
            vocabulary: vocabulary,
            preferences: preferences
        )
        guard speech.status == .listening else {
            isRecordingMeeting = false
            return
        }
        liveActivity.updateListening(mode: .notes, audioLevel: 0.5, isMeeting: true)

        meetingSegmentTimer?.cancel()
        meetingSegmentTimer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                await MainActor.run {
                    self?.captureRollingMeetingSegment()
                }
            }
        }
    }

    private func captureRollingMeetingSegment() {
        guard isRecordingMeeting else { return }
        let fullRaw = speech.liveRawTranscript
        guard fullRaw.count > lastCommittedMeetingRawLength + 20 else { return }

        let startIndex = fullRaw.index(fullRaw.startIndex, offsetBy: min(lastCommittedMeetingRawLength, fullRaw.count))
        let slice = String(fullRaw[startIndex...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !slice.isEmpty else { return }

        let cleaned = cleanupEngine.clean(
            rawTranscript: slice,
            mode: .standard,
            vocabulary: vocabulary,
            preferences: preferences
        ).cleanedText

        if !cleaned.isEmpty {
            let elapsed = activeMeetingStartedAt.map { Date().timeIntervalSince($0) } ?? speech.elapsedSeconds
            activeMeetingSegments.append(MeetingSegment(timestampSeconds: elapsed, text: cleaned))
            lastCommittedMeetingRawLength = fullRaw.count
        }
    }

    func stopAndSummarizeMeeting() async -> MeetingNote? {
        guard isRecordingMeeting else { return nil }
        meetingSegmentTimer?.cancel()
        isRecordingMeeting = false
        isFinalizingMeeting = true
        defer { isFinalizingMeeting = false }

        let finalRaw = speech.liveRawTranscript
        let duration = activeMeetingStartedAt.map { Date().timeIntervalSince($0) } ?? speech.elapsedSeconds
        _ = await speech.stopAndFinalize()

        if finalRaw.count > lastCommittedMeetingRawLength {
            let startIndex = finalRaw.index(finalRaw.startIndex, offsetBy: min(lastCommittedMeetingRawLength, finalRaw.count))
            let tail = String(finalRaw[startIndex...]).trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanedTail = cleanupEngine.clean(
                rawTranscript: tail,
                mode: .standard,
                vocabulary: vocabulary,
                preferences: preferences
            ).cleanedText
            if !cleanedTail.isEmpty {
                activeMeetingSegments.append(MeetingSegment(timestampSeconds: duration, text: cleanedTail))
            }
        }

        if speech.isFlowAudioSessionWarm {
            liveActivity.startStandby(mode: selectedMode)
        } else {
            liveActivity.endAll()
        }

        guard !activeMeetingSegments.isEmpty else {
            showToast("No speech captured in meeting")
            return nil
        }

        let breakdown = await enhancer.synthesizeMeeting(
            segments: activeMeetingSegments,
            useOnDeviceIntelligence: preferences.useOnDeviceIntelligence
        )

        let note = MeetingNote(
            title: breakdown.title,
            createdAt: activeMeetingStartedAt ?? Date(),
            durationSeconds: duration,
            segments: activeMeetingSegments,
            summary: breakdown.summary,
            decisions: breakdown.decisions,
            actionItems: breakdown.actionItems
        )

        store.saveMeeting(note)
        meetings = store.loadMeetings()
        activeMeetingSegments = []
        activeMeetingStartedAt = nil

        if preferences.localSyncEnabled && subscriptions.activePlan.canUseLocalPeerSync {
            broadcastLocalSync()
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        showToast("Meeting saved on-device (30d)")
        return note
    }

    func updateMeeting(_ note: MeetingNote) {
        store.saveMeeting(note)
        meetings = store.loadMeetings()
    }

    func deleteMeeting(id: UUID) {
        store.deleteMeeting(id: id)
        meetings = store.loadMeetings()
    }

    // MARK: - History & Vocabulary

    func deleteHistoryItem(id: UUID) {
        store.deleteDictation(id: id)
        history = store.loadHistory()
    }

    func wipeAllLocalData() {
        store.wipeAllData()
        history = []
        meetings = []
        currentRawText = ""
        currentCleanedText = ""
        previousCleanedText = nil
        showToast("All on-device data permanently wiped")
    }

    func addVocabulary(spoken: String, replacement: String) {
        let cleanSpoken = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanRep = replacement.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanSpoken.isEmpty, !cleanRep.isEmpty else { return }
        vocabulary.insert(VocabularyEntry(spokenPhrase: cleanSpoken, replacement: cleanRep), at: 0)
        store.saveVocabulary(vocabulary)
        if preferences.localSyncEnabled && subscriptions.activePlan.canUseLocalPeerSync {
            broadcastLocalSync()
        }
    }

    func deleteVocabulary(id: UUID) {
        vocabulary.removeAll { $0.id == id }
        store.saveVocabulary(vocabulary)
    }

    // MARK: - Flow Keyboard Session & Deep Links

    func handleDeepLink(_ url: URL) {
        guard url.scheme == KivoConstants.flowURLScheme else { return }
        if url.host == KivoConstants.flowWarmupHost {
            warmFlowKeyboardSession()
        }
    }

    func warmFlowKeyboardSession() {
        speech.warmFlowAudioSession()
        liveActivity.startStandby(kind: "Flow Keyboard", mode: selectedMode)
        syncBridgeState(statusMessage: "Flow Ready · Return to your app")
        showToast("Flow Keyboard session ready")
    }

    func stopFlowKeyboardSession() {
        speech.coolDownFlowAudioSession()
        liveActivity.endAll()
        syncBridgeState(statusMessage: "Ready · On-Device")
    }

    func syncBridgeState(statusMessage: String? = nil) {
        var state = bridge.readState()
        state.isSessionWarm = speech.isFlowAudioSessionWarm
        state.isRecording = speech.status == .listening
        state.isProcessing = speech.status == .processing
        state.activeMode = selectedMode
        state.activePlan = subscriptions.activePlan
        if let statusMessage {
            state.statusMessage = statusMessage
        }
        bridge.writeState(state, notify: .stateUpdated)
    }

    var isFlowKeyboardInstalledInSystem: Bool {
        let modes = UITextInputMode.activeInputModes
        if modes.contains(where: { ($0.value(forKey: "identifier") as? String)?.contains("space.trykivo.ios.keyboard") == true }) {
            return true
        }
        if let keyboards = UserDefaults.standard.object(forKey: "AppleKeyboards") as? [String] {
            return keyboards.contains(where: { $0.contains("space.trykivo.ios.keyboard") })
        }
        return false
    }

    // MARK: - Darwin IPC Handlers for Flow Keyboard

    private func registerFlowKeyboardObservers() {
        let ptr = Unmanaged.passUnretained(self).toOpaque()
        bridgeObserverToken = ptr

        bridge.observe(.requestStartDictation, observer: ptr) { _, observer, _, _, _ in
            guard let observer else { return }
            let container = Unmanaged<AppContainer>.fromOpaque(observer).takeUnretainedValue()
            Task { @MainActor in
                await container.handleKeyboardStartRequest()
            }
        }

        bridge.observe(.requestStopDictation, observer: ptr) { _, observer, _, _, _ in
            guard let observer else { return }
            let container = Unmanaged<AppContainer>.fromOpaque(observer).takeUnretainedValue()
            Task { @MainActor in
                await container.handleKeyboardStopRequest()
            }
        }

        bridge.observe(.requestCancelDictation, observer: ptr) { _, observer, _, _, _ in
            guard let observer else { return }
            let container = Unmanaged<AppContainer>.fromOpaque(observer).takeUnretainedValue()
            Task { @MainActor in
                container.cancelDictation()
                container.syncBridgeState(statusMessage: "Cancelled · On-Device")
            }
        }
    }

    private func handleKeyboardStartRequest() async {
        guard subscriptions.activePlan.canUseFlowKeyboard else {
            syncBridgeState(statusMessage: "Upgrade to Kivo Pro for Flow Keyboard")
            return
        }
        let requestedMode = bridge.readRequestedMode()
        selectedMode = requestedMode
        speech.activeEngineTier = subscriptions.activeEngineTier
        await speech.startDictation(
            mode: requestedMode,
            vocabulary: vocabulary,
            preferences: preferences
        )
        liveActivity.updateListening(mode: requestedMode, audioLevel: 0.5)
        syncBridgeState(statusMessage: "Listening (\(requestedMode.title))…")
    }

    private func handleKeyboardStopRequest() async {
        let mode = selectedMode
        syncBridgeState(statusMessage: "Cleaning text…")
        liveActivity.updateProcessing(mode: mode)
        if let entry = await speech.stopAndFinalize() {
            let keyboardEntry = DictationEntry(
                rawText: entry.rawText,
                cleanedText: entry.cleanedText,
                mode: mode,
                durationSeconds: entry.durationSeconds,
                source: .flowKeyboard
            )
            if preferences.saveHistory30Days {
                store.appendDictation(keyboardEntry)
                history = store.loadHistory()
            }
            bridge.publishCleanedText(entry.cleanedText, mode: mode)
        } else {
            bridge.publishCleanedText("", mode: mode)
        }
        liveActivity.startStandby(kind: "Flow Keyboard", mode: mode)
    }

    // MARK: - Local Peer Sync

    private func configureSyncCallbacks() {
        syncService.onReceiveEnvelope = { [weak self] envelope in
            guard let self else { return }
            let now = Date()
            // Merge vocabulary
            var vocabMap = Dictionary(uniqueKeysWithValues: self.vocabulary.map { ($0.spokenPhrase.lowercased(), $0) })
            for item in envelope.vocabulary {
                vocabMap[item.spokenPhrase.lowercased()] = item
            }
            self.vocabulary = Array(vocabMap.values).sorted { $0.createdAt > $1.createdAt }
            self.store.saveVocabulary(self.vocabulary)

            // Merge non-expired dictations (< 30 days strictly preserved)
            if self.preferences.saveHistory30Days {
                for entry in envelope.recentDictations where !entry.isExpired(asOf: now) {
                    self.store.appendDictation(entry, asOf: now)
                }
                self.history = self.store.loadHistory(asOf: now)
            }

            // Merge non-expired meetings (< 30 days strictly preserved)
            for meeting in envelope.recentMeetings where !meeting.isExpired(asOf: now) {
                self.store.saveMeeting(meeting, asOf: now)
            }
            self.meetings = self.store.loadMeetings(asOf: now)
            self.showToast("Synced locally with \(envelope.senderName)")
        }
    }

    func broadcastLocalSync() {
        let envelope = LocalSyncEnvelope(
            senderName: UIDevice.current.name,
            vocabulary: vocabulary,
            recentDictations: Array(history.prefix(50)),
            recentMeetings: Array(meetings.prefix(20))
        )
        syncService.broadcast(envelope: envelope)
    }

    func showToast(_ message: String) {
        withAnimation(KivoTheme.smoothCurve) {
            toastMessage = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if toastMessage == message {
                withAnimation(KivoTheme.smoothCurve) {
                    toastMessage = nil
                }
            }
        }
    }
}
