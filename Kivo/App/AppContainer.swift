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

    // UI navigation & sheets
    var selectedTab: KivoTab = .dictate
    var selectedMode: DictationMode = .standard
    var showPaywall: Bool = false
    var showPrivacyLedger: Bool = false
    var showLocalSyncSheet: Bool = false
    var showKeyboardTestPad: Bool = false
    var toastMessage: String?

    // Persistent on-device data (30-day max retention for history & meetings)
    var history: [DictationEntry] = []
    var meetings: [MeetingNote] = []
    var vocabulary: [VocabularyEntry] = []
    var preferences: CleanupPreferences = CleanupPreferences()
    var lastPurgeReport: RetentionPurgeReport?
    var localVaultBytes: Int64 = 0

    // Dictate studio state
    var currentRawText: String = ""
    var currentCleanedText: String = ""
    var currentCleanupStats: CleanupResult?
    var previousCleanedText: String?
    var lastEntryID: UUID?

    // Active meeting recording state
    var isRecordingMeeting: Bool = false
    var isMeetingPaused: Bool = false
    var isFinalizingMeeting: Bool = false
    var activeMeetingTitleDraft: String = ""
    var activeMeetingStartedAt: Date?
    var activeMeetingSegments: [MeetingSegment] = []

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
        configureSpeechCallbacks()
        configureSyncCallbacks()
        registerFlowKeyboardObservers()

        Task {
            await subscriptions.loadProducts()
            speech.activeEngineTier = subscriptions.activeEngineTier
            syncBridgeState()
            // Automatically install & verify the on-device speech model for immediate offline testing.
            await modelManager.ensureInstalledIfNeeded(for: subscriptions.activeEngineTier)
            if subscriptions.activeEngineTier == .precision {
                await modelManager.ensureInstalledIfNeeded(for: .compact)
            }
        }
    }

    // MARK: - Computed Metrics

    var totalWordsDictated30d: Int {
        history.reduce(0) { acc, entry in
            acc + entry.cleanedText.split(whereSeparator: \.isWhitespace).count
        }
    }

    var estimatedMinutesSaved30d: Int {
        // Avg typing ~38 WPM vs speaking ~140 WPM -> ~1 min saved per 55 words
        max(0, totalWordsDictated30d / 55)
    }

    var recentSnippetsForKeyboard: [FlowHistorySnippet] {
        Array(history.prefix(10)).map {
            FlowHistorySnippet(id: $0.id, modeTitle: $0.mode.title, text: $0.cleanedText, createdAt: $0.createdAt)
        }
    }

    // MARK: - Lifecycle & 30-Day Retention

    func loadAllLocalData() {
        lastPurgeReport = store.purgeExpiredItems()
        preferences = store.loadPreferences()
        history = preferences.saveHistory30Days ? store.loadHistory() : []
        meetings = store.loadMeetings()
        vocabulary = store.loadVocabulary()
        localVaultBytes = store.localVaultByteSize()
        speech.activeEngineTier = subscriptions.activeEngineTier
        if preferences.localSyncEnabled && subscriptions.activePlan.canUseLocalPeerSync {
            syncService.startDiscovery()
        }
        syncBridgeState()
    }

    @discardableResult
    func performRetentionPurge() -> RetentionPurgeReport {
        let report = store.purgeExpiredItems()
        lastPurgeReport = report
        if report.totalPurged > 0 {
            history = preferences.saveHistory30Days ? store.loadHistory() : []
            meetings = store.loadMeetings()
        }
        localVaultBytes = store.localVaultByteSize()
        syncBridgeState()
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
        localVaultBytes = store.localVaultByteSize()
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
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        selectedMode = mode
        syncBridgeState()

        if !currentRawText.isEmpty && speech.status == .idle {
            Task {
                previousCleanedText = currentCleanedText
                let (reformatted, stats) = await speech.reformat(
                    rawText: currentRawText,
                    to: mode,
                    vocabulary: vocabulary,
                    preferences: preferences
                )
                currentCleanedText = reformatted
                currentCleanupStats = stats
            }
        }
    }

    func loadEntryIntoDictateCanvas(_ entry: DictationEntry) {
        selectedMode = entry.mode
        currentRawText = entry.rawText
        currentCleanedText = entry.cleanedText
        currentCleanupStats = cleanupEngine.clean(
            rawTranscript: entry.rawText,
            mode: entry.mode,
            vocabulary: vocabulary,
            preferences: preferences
        )
        selectedTab = .dictate
        showToast("Loaded into Dictate studio")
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
            preferences: preferences,
            continuousMeeting: false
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
        currentCleanupStats = speech.lastCleanupStats
        lastEntryID = entry.id

        if preferences.saveHistory30Days {
            store.appendDictation(entry)
            history = store.loadHistory()
            localVaultBytes = store.localVaultByteSize()
        }
        syncBridgeState()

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
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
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
            localVaultBytes = store.localVaultByteSize()
            lastEntryID = nil
        }
        syncBridgeState()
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
        currentCleanupStats = nil
    }

    // MARK: - Meeting Notes (Plus & Lifetime, Rolling Multi-Minute RAM Capture)

    func startMeetingRecording() async {
        guard subscriptions.activePlan.canUseMeetingNotes else {
            showPaywall = true
            return
        }
        guard !isRecordingMeeting else { return }

        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        isRecordingMeeting = true
        isMeetingPaused = false
        activeMeetingStartedAt = Date()
        activeMeetingSegments = []
        speech.activeEngineTier = subscriptions.activeEngineTier

        await speech.startDictation(
            mode: .standard,
            vocabulary: vocabulary,
            preferences: preferences,
            continuousMeeting: true
        )
        guard speech.status == .listening else {
            isRecordingMeeting = false
            return
        }
        liveActivity.updateListening(mode: .notes, audioLevel: 0.5, isMeeting: true)
    }

    func togglePauseMeeting() async {
        guard isRecordingMeeting else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if isMeetingPaused {
            isMeetingPaused = false
            await speech.resumeContinuousCapture()
            liveActivity.updateListening(mode: .notes, audioLevel: 0.5, isMeeting: true)
        } else {
            isMeetingPaused = true
            speech.pauseContinuousCapture()
            liveActivity.startStandby(kind: "Meeting Paused", mode: .notes)
        }
    }

    func addMeetingBookmarkMarker() {
        guard isRecordingMeeting else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let elapsed = speech.elapsedSeconds
        let current = speech.liveCleanedTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = current.isEmpty ? "Key moment marked" : "★ \(current)"
        activeMeetingSegments.append(MeetingSegment(timestampSeconds: elapsed, text: label))
        showToast("Moment bookmarked")
    }

    func stopAndSummarizeMeeting() async -> MeetingNote? {
        guard isRecordingMeeting else { return nil }
        isRecordingMeeting = false
        isMeetingPaused = false
        isFinalizingMeeting = true
        defer { isFinalizingMeeting = false }

        let duration = speech.elapsedSeconds
        if let tailEntry = await speech.stopAndFinalize(), !tailEntry.cleanedText.isEmpty {
            activeMeetingSegments.append(MeetingSegment(timestampSeconds: duration, text: tailEntry.cleanedText))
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

        let chosenTitle = activeMeetingTitleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = MeetingNote(
            title: chosenTitle.isEmpty ? breakdown.title : chosenTitle,
            createdAt: activeMeetingStartedAt ?? Date(),
            durationSeconds: duration,
            segments: activeMeetingSegments,
            summary: breakdown.summary,
            decisions: breakdown.decisions,
            actionItems: breakdown.actionItems
        )

        store.saveMeeting(note)
        meetings = store.loadMeetings()
        localVaultBytes = store.localVaultByteSize()
        activeMeetingSegments = []
        activeMeetingTitleDraft = ""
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
        localVaultBytes = store.localVaultByteSize()
    }

    func deleteMeeting(id: UUID) {
        store.deleteMeeting(id: id)
        meetings = store.loadMeetings()
        localVaultBytes = store.localVaultByteSize()
    }

    // MARK: - History & Vocabulary

    func deleteHistoryItem(id: UUID) {
        store.deleteDictation(id: id)
        history = store.loadHistory()
        localVaultBytes = store.localVaultByteSize()
        syncBridgeState()
    }

    func wipeAllLocalData() {
        store.wipeAllData()
        history = []
        meetings = []
        currentRawText = ""
        currentCleanedText = ""
        currentCleanupStats = nil
        previousCleanedText = nil
        localVaultBytes = store.localVaultByteSize()
        syncBridgeState()
        showToast("All on-device data permanently wiped")
    }

    func addVocabulary(spoken: String, replacement: String) {
        let cleanSpoken = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanRep = replacement.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanSpoken.isEmpty, !cleanRep.isEmpty else { return }
        vocabulary.removeAll { $0.spokenPhrase.caseInsensitiveCompare(cleanSpoken) == .orderedSame }
        vocabulary.insert(VocabularyEntry(spokenPhrase: cleanSpoken, replacement: cleanRep), at: 0)
        store.saveVocabulary(vocabulary)
        localVaultBytes = store.localVaultByteSize()
        if preferences.localSyncEnabled && subscriptions.activePlan.canUseLocalPeerSync {
            broadcastLocalSync()
        }
    }

    func updateVocabulary(_ entry: VocabularyEntry) {
        if let idx = vocabulary.firstIndex(where: { $0.id == entry.id }) {
            vocabulary[idx] = entry
            store.saveVocabulary(vocabulary)
            localVaultBytes = store.localVaultByteSize()
        }
    }

    func addVocabularyPresetPack(_ items: [(String, String)]) {
        for (spoken, replacement) in items {
            addVocabulary(spoken: spoken, replacement: replacement)
        }
        showToast("Added \(items.count) terms to Your Words")
    }

    func deleteVocabulary(id: UUID) {
        vocabulary.removeAll { $0.id == id }
        store.saveVocabulary(vocabulary)
        localVaultBytes = store.localVaultByteSize()
    }

    // MARK: - Flow Keyboard Session & Deep Links

    func handleDeepLink(_ url: URL) {
        guard url.scheme == KivoConstants.flowURLScheme else { return }
        if url.host == KivoConstants.flowWarmupHost {
            if !subscriptions.activePlan.canUseFlowKeyboard {
                showPaywall = true
                return
            }
            warmFlowKeyboardSession()
        }
    }

    func warmFlowKeyboardSession() {
        speech.warmFlowAudioSession()
        liveActivity.startStandby(kind: "Flow Keyboard", mode: selectedMode)
        syncBridgeState(statusMessage: "Flow Ready · Switch back to type by voice")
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
        state.recentSnippets = recentSnippetsForKeyboard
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

    // MARK: - Speech & Darwin IPC Wiring

    private func configureSpeechCallbacks() {
        speech.onLivePartialUpdate = { [weak self] partial, level in
            guard let self else { return }
            if self.speech.isFlowAudioSessionWarm && !self.isRecordingMeeting {
                self.bridge.publishLivePartial(partial, audioLevel: level)
            }
        }
        speech.onChunkFinalized = { [weak self] chunkText, timestamp in
            guard let self, self.isRecordingMeeting else { return }
            self.activeMeetingSegments.append(MeetingSegment(timestampSeconds: timestamp, text: chunkText))
        }
    }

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
            syncBridgeState(statusMessage: "Upgrade to Kivo Pro ($3/mo) for Flow Keyboard")
            return
        }
        let requestedMode = bridge.readRequestedMode()
        selectedMode = requestedMode
        speech.activeEngineTier = subscriptions.activeEngineTier
        await speech.startDictation(
            mode: requestedMode,
            vocabulary: vocabulary,
            preferences: preferences,
            continuousMeeting: false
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
                localVaultBytes = store.localVaultByteSize()
            }
            bridge.publishCleanedText(entry.cleanedText, mode: mode, recentSnippets: recentSnippetsForKeyboard)
        } else {
            bridge.publishCleanedText("", mode: mode, recentSnippets: recentSnippetsForKeyboard)
        }
        liveActivity.startStandby(kind: "Flow Keyboard", mode: mode)
    }

    // MARK: - Local Peer Sync

    private func configureSyncCallbacks() {
        syncService.onReceiveEnvelope = { [weak self] envelope in
            guard let self else { return }
            let now = Date()
            var vocabMap = Dictionary(uniqueKeysWithValues: self.vocabulary.map { ($0.spokenPhrase.lowercased(), $0) })
            for item in envelope.vocabulary {
                vocabMap[item.spokenPhrase.lowercased()] = item
            }
            self.vocabulary = Array(vocabMap.values).sorted { $0.createdAt > $1.createdAt }
            self.store.saveVocabulary(self.vocabulary)

            if self.preferences.saveHistory30Days {
                for entry in envelope.recentDictations where !entry.isExpired(asOf: now) {
                    self.store.appendDictation(entry, asOf: now)
                }
                self.history = self.store.loadHistory(asOf: now)
            }

            for meeting in envelope.recentMeetings where !meeting.isExpired(asOf: now) {
                self.store.saveMeeting(meeting, asOf: now)
            }
            self.meetings = self.store.loadMeetings(asOf: now)
            self.localVaultBytes = self.store.localVaultByteSize()
            self.syncBridgeState()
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
            try? await Task.sleep(nanoseconds: 2_300_000_000)
            if toastMessage == message {
                withAnimation(KivoTheme.smoothCurve) {
                    toastMessage = nil
                }
            }
        }
    }
}
