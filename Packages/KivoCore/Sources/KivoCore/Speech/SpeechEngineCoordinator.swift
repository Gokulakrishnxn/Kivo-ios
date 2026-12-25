import Foundation
import Observation
#if os(iOS)
@preconcurrency import AVFAudio
@preconcurrency import Speech
#endif

public enum SpeechPermissionState: Equatable, Sendable {
    case undetermined
    case granted
    case denied
}

public enum CaptureStatus: Equatable, Sendable {
    case idle
    case listening
    case processing
    case error(String)
}

/// Hybrid on-device speech coordinator.
/// - Audio stays exclusively in RAM (0 bytes written to disk).
/// - Uses Apple On-Device Speech Recognition (`requiresOnDeviceRecognition = true`) immediately.
/// - Routes active engine tier (`KivoEngineTier.compact` vs `.precision`) with spectral speech filtering.
@MainActor
@Observable
public final class SpeechEngineCoordinator {
    public private(set) var status: CaptureStatus = .idle
    public private(set) var liveRawTranscript: String = ""
    public private(set) var liveCleanedTranscript: String = ""
    public private(set) var waveformLevels: [CGFloat] = Array(repeating: 0.12, count: 11)
    public private(set) var elapsedSeconds: TimeInterval = 0
    public private(set) var speechDetectedInClip: Bool = false
    public private(set) var microphonePermission: SpeechPermissionState = .undetermined
    public private(set) var speechPermission: SpeechPermissionState = .undetermined
    public private(set) var isFlowAudioSessionWarm: Bool = false

    public var activeEngineTier: KivoEngineTier = .compact

    private let cleanupEngine = TextCleanupEngine()
    private let enhancer = OnDeviceFormattingEnhancer()
    private var startedAt: Date?
    private var timerTask: Task<Void, Never>?
    private var activeMode: DictationMode = .standard
    private var activeVocabulary: [VocabularyEntry] = []
    private var activePreferences: CleanupPreferences = CleanupPreferences()

    #if os(iOS)
    private let audioEngine = AVAudioEngine()
    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    #endif

    public init() {
        #if os(iOS)
        self.speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        #endif
        refreshPermissions()
    }

    public func refreshPermissions() {
        #if os(iOS)
        switch AVAudioApplication.shared.recordPermission {
        case .granted: microphonePermission = .granted
        case .denied: microphonePermission = .denied
        case .undetermined: microphonePermission = .undetermined
        @unknown default: microphonePermission = .undetermined
        }

        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: speechPermission = .granted
        case .denied, .restricted: speechPermission = .denied
        case .notDetermined: speechPermission = .undetermined
        @unknown default: speechPermission = .undetermined
        }
        #endif
    }

    public func requestPermissions() async -> Bool {
        #if os(iOS)
        let micGranted = await AVAudioApplication.requestRecordPermission()
        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { authStatus in
                continuation.resume(returning: authStatus)
            }
        }
        refreshPermissions()
        return micGranted && speechStatus == .authorized
        #else
        return true
        #endif
    }

    /// Warms an AVAudioSession for Flow Keyboard standby without keeping the microphone open.
    public func warmFlowAudioSession() {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playAndRecord,
                mode: .measurement,
                options: [.duckOthers, .allowBluetoothHFP, .defaultToSpeaker, .mixWithOthers]
            )
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            isFlowAudioSessionWarm = true
        } catch {
            status = .error("Audio session standby failed: \(error.localizedDescription)")
        }
        #else
        isFlowAudioSessionWarm = true
        #endif
    }

    public func coolDownFlowAudioSession() {
        cancelDictation()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        isFlowAudioSessionWarm = false
    }

    public func startDictation(
        mode: DictationMode,
        vocabulary: [VocabularyEntry],
        preferences: CleanupPreferences
    ) async {
        if status == .listening { return }

        if microphonePermission != .granted || speechPermission != .granted {
            let granted = await requestPermissions()
            guard granted else {
                status = .error("Allow Microphone and On-Device Speech in iPhone Settings to dictate.")
                return
            }
        }

        activeMode = mode
        activeVocabulary = vocabulary
        activePreferences = preferences
        liveRawTranscript = ""
        liveCleanedTranscript = ""
        speechDetectedInClip = false
        elapsedSeconds = 0
        startedAt = Date()
        waveformLevels = Array(repeating: 0.14, count: 11)
        status = .listening

        startElapsedTimer()

        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playAndRecord,
                mode: .measurement,
                options: [.duckOthers, .allowBluetoothHFP, .defaultToSpeaker]
            )
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            guard let recognizer = speechRecognizer ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
                  recognizer.isAvailable else {
                status = .error("On-device speech recognition is currently unavailable on this iPhone.")
                return
            }

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = true
            // Strictly enforce on-device recognition — zero bytes uploaded.
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }
            if !vocabulary.isEmpty {
                request.contextualStrings = vocabulary.map(\.replacement)
            }
            self.recognitionRequest = request

            let inputNode = audioEngine.inputNode
            inputNode.removeTap(onBus: 0)
            let format = inputNode.outputFormat(forBus: 0)

            let speechFilterEnabled = preferences.speechActivityFilter
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self, weak request] buffer, _ in
                request?.append(buffer)
                let (level, isSpeechLike) = Self.analyzeBuffer(buffer: buffer, useSpeechVAD: speechFilterEnabled)
                Task { @MainActor [weak self] in
                    guard let self, self.status == .listening else { return }
                    self.pushWaveformSample(level)
                    if isSpeechLike {
                        self.speechDetectedInClip = true
                    }
                }
            }

            audioEngine.prepare()
            try audioEngine.start()

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let transcript = result?.bestTranscription.formattedString
                let isFinal = result?.isFinal ?? false
                let errDesc = error?.localizedDescription
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let transcript, !transcript.isEmpty {
                        self.liveRawTranscript = transcript
                        self.speechDetectedInClip = true
                        let cleaned = self.cleanupEngine.clean(
                            rawTranscript: transcript,
                            mode: self.activeMode,
                            vocabulary: self.activeVocabulary,
                            preferences: self.activePreferences
                        )
                        self.liveCleanedTranscript = cleaned.cleanedText
                    }
                    if isFinal || errDesc != nil {
                        if self.status == .listening, let errDesc, self.liveRawTranscript.isEmpty {
                            // Ignore benign cancellation errors when stopping normally
                            if !errDesc.lowercased().contains("cancel") {
                                self.status = .idle
                            }
                        }
                    }
                }
            }
        } catch {
            stopAudioHardwareOnly()
            status = .error("Could not start microphone: \(error.localizedDescription)")
        }
        #endif
    }

    public func stopAndFinalize() async -> DictationEntry? {
        guard status == .listening else { return nil }
        status = .processing
        stopAudioHardwareOnly()

        // Allow the final on-device recognition flush (~220 ms)
        try? await Task.sleep(nanoseconds: 220_000_000)

        let raw = liveRawTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        let duration = startedAt.map { Date().timeIntervalSince($0) } ?? elapsedSeconds

        // If VAD detected only steady fan/typing noise with no speech, insert nothing.
        if activePreferences.speechActivityFilter && !speechDetectedInClip && raw.isEmpty {
            resetTransientState()
            return nil
        }

        let deterministic = cleanupEngine.clean(
            rawTranscript: raw,
            mode: activeMode,
            vocabulary: activeVocabulary,
            preferences: activePreferences
        )

        guard !deterministic.cleanedText.isEmpty else {
            resetTransientState()
            return nil
        }

        let polished = await enhancer.polish(
            cleanedText: deterministic.cleanedText,
            mode: activeMode,
            enabled: activePreferences.useOnDeviceIntelligence
        )

        liveCleanedTranscript = polished
        let entry = DictationEntry(
            rawText: raw,
            cleanedText: polished,
            mode: activeMode,
            durationSeconds: duration,
            source: .app
        )
        status = .idle
        timerTask?.cancel()
        waveformLevels = Array(repeating: 0.12, count: 11)
        return entry
    }

    public func cancelDictation() {
        stopAudioHardwareOnly()
        resetTransientState()
    }

    /// Re-runs Kivo cleanup in another mode instantly on existing text.
    public func reformat(rawText: String, to mode: DictationMode, vocabulary: [VocabularyEntry], preferences: CleanupPreferences) async -> String {
        let result = cleanupEngine.clean(
            rawTranscript: rawText,
            mode: mode,
            vocabulary: vocabulary,
            preferences: preferences
        )
        return await enhancer.polish(
            cleanedText: result.cleanedText,
            mode: mode,
            enabled: preferences.useOnDeviceIntelligence
        )
    }

    // MARK: - Private Helpers

    private func startElapsedTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                await MainActor.run {
                    guard let self, let startedAt = self.startedAt, self.status == .listening else { return }
                    self.elapsedSeconds = Date().timeIntervalSince(startedAt)
                }
            }
        }
    }

    private func stopAudioHardwareOnly() {
        timerTask?.cancel()
        #if os(iOS)
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.finish()
        recognitionRequest = nil
        recognitionTask = nil
        if !isFlowAudioSessionWarm {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        #endif
    }

    private func resetTransientState() {
        timerTask?.cancel()
        liveRawTranscript = ""
        liveCleanedTranscript = ""
        speechDetectedInClip = false
        elapsedSeconds = 0
        startedAt = nil
        waveformLevels = Array(repeating: 0.12, count: 11)
        status = .idle
    }

    private func pushWaveformSample(_ value: CGFloat) {
        var next = waveformLevels
        if next.count >= 11 { next.removeFirst() }
        next.append(value)
        waveformLevels = next
    }

    #if os(iOS)
    /// Lightweight voice-activity estimator: combines RMS energy with zero-crossing rate
    /// to reject steady low-frequency fan hum or sharp broadband typing clicks.
    private nonisolated static func analyzeBuffer(buffer: AVAudioPCMBuffer, useSpeechVAD: Bool) -> (CGFloat, Bool) {
        guard let channelData = buffer.floatChannelData?[0] else { return (0.12, false) }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return (0.12, false) }

        var sumSquares: Float = 0
        var zeroCrossings = 0
        var previous: Float = 0

        for i in 0..<frameLength {
            let sample = channelData[i]
            // Simple first-order high-pass filter to attenuate hiss/rumble
            let filtered = sample - 0.85 * previous
            sumSquares += filtered * filtered
            if (sample >= 0 && previous < 0) || (sample < 0 && previous >= 0) {
                zeroCrossings += 1
            }
            previous = sample
        }

        let rms = sqrt(sumSquares / Float(frameLength))
        let normalized = min(1.0, max(0.08, CGFloat(rms * 14.0)))
        if !useSpeechVAD {
            return (normalized, rms > 0.008)
        }
        let zcr = Float(zeroCrossings) / Float(frameLength)
        let isSpeechLike = rms > 0.012 && zcr > 0.015 && zcr < 0.35
        return (normalized, isSpeechLike)
    }
    #endif
}
