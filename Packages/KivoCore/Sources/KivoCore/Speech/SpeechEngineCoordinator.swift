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
    case paused
    case processing
    case error(String)
}

/// Hybrid on-device speech coordinator supporting both instant dictation and long-form continuous
/// meeting capture with automatic chunk rotation (~45s) so multi-minute meetings never stall.
/// - Audio stays exclusively in RAM (0 bytes written to disk).
/// - Uses Apple On-Device Speech Recognition (`requiresOnDeviceRecognition = true`) immediately.
/// - Streams live partial transcripts & energy levels to UI, Flow Keyboard, and Dynamic Island.
@MainActor
@Observable
public final class SpeechEngineCoordinator {
    public private(set) var status: CaptureStatus = .idle
    public private(set) var liveRawTranscript: String = ""
    public private(set) var liveCleanedTranscript: String = ""
    public private(set) var lastCleanupStats: CleanupResult?
    public private(set) var waveformLevels: [CGFloat] = Array(repeating: 0.14, count: 13)
    public private(set) var currentAudioLevel: Double = 0.12
    public private(set) var elapsedSeconds: TimeInterval = 0
    public private(set) var speechDetectedInClip: Bool = false
    public private(set) var microphonePermission: SpeechPermissionState = .undetermined
    public private(set) var speechPermission: SpeechPermissionState = .undetermined
    public private(set) var isFlowAudioSessionWarm: Bool = false

    public var activeEngineTier: KivoEngineTier = .compact
    public var onLivePartialUpdate: ((String, Double) -> Void)?
    public var onChunkFinalized: ((String, TimeInterval) -> Void)?

    private let cleanupEngine = TextCleanupEngine()
    private let enhancer = OnDeviceFormattingEnhancer()
    private var startedAt: Date?
    private var accumulatedPausedDuration: TimeInterval = 0
    private var pauseStartedAt: Date?
    private var chunkStartedAt: Date?
    private var timerTask: Task<Void, Never>?
    private var activeMode: DictationMode = .standard
    private var activeVocabulary: [VocabularyEntry] = []
    private var activePreferences: CleanupPreferences = CleanupPreferences()
    private var isContinuousMeetingMode: Bool = false
    private var lastPartialBroadcastTime: Date = .distantPast

    #if os(iOS)
    private let audioEngine = AVAudioEngine()
    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var silentKeepAlivePlayer: AVAudioPlayer?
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

    /// Warms an ultra-low-power silent background audio keepalive so Kivo stays responsive to
    /// Flow Keyboard Darwin signals while keeping the microphone strictly closed until Speak is pressed.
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
            startSilentKeepAliveIfNeeded()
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
        silentKeepAlivePlayer?.stop()
        silentKeepAlivePlayer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        isFlowAudioSessionWarm = false
    }

    public func startDictation(
        mode: DictationMode,
        vocabulary: [VocabularyEntry],
        preferences: CleanupPreferences,
        continuousMeeting: Bool = false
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
        isContinuousMeetingMode = continuousMeeting
        liveRawTranscript = ""
        liveCleanedTranscript = ""
        lastCleanupStats = nil
        speechDetectedInClip = false
        elapsedSeconds = 0
        accumulatedPausedDuration = 0
        pauseStartedAt = nil
        startedAt = Date()
        chunkStartedAt = Date()
        waveformLevels = Array(repeating: 0.14, count: 13)
        status = .listening

        startElapsedTimer()
        await startRecognitionStream()
    }

    public func pauseContinuousCapture() {
        guard status == .listening, isContinuousMeetingMode else { return }
        pauseStartedAt = Date()
        let currentRaw = liveRawTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        if !currentRaw.isEmpty {
            let cleaned = cleanupEngine.clean(
                rawTranscript: currentRaw,
                mode: activeMode,
                vocabulary: activeVocabulary,
                preferences: activePreferences
            ).cleanedText
            if !cleaned.isEmpty {
                onChunkFinalized?(cleaned, elapsedSeconds)
            }
        }
        liveRawTranscript = ""
        liveCleanedTranscript = ""
        stopAudioHardwareOnly(keepSessionWarm: true)
        status = .paused
    }

    public func resumeContinuousCapture() async {
        guard status == .paused, isContinuousMeetingMode else { return }
        if let pausedAt = pauseStartedAt {
            accumulatedPausedDuration += Date().timeIntervalSince(pausedAt)
            pauseStartedAt = nil
        }
        chunkStartedAt = Date()
        status = .listening
        startElapsedTimer()
        await startRecognitionStream()
    }

    public func stopAndFinalize() async -> DictationEntry? {
        guard status == .listening || status == .paused else { return nil }
        let wasPaused = status == .paused
        status = .processing
        stopAudioHardwareOnly(keepSessionWarm: isFlowAudioSessionWarm)

        if !wasPaused {
            try? await Task.sleep(nanoseconds: 240_000_000)
        }

        let raw = liveRawTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        let duration = elapsedSeconds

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
        lastCleanupStats = deterministic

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
        isContinuousMeetingMode = false
        timerTask?.cancel()
        waveformLevels = Array(repeating: 0.14, count: 13)
        return entry
    }

    public func cancelDictation() {
        stopAudioHardwareOnly(keepSessionWarm: isFlowAudioSessionWarm)
        resetTransientState()
    }

    public func reformat(
        rawText: String,
        to mode: DictationMode,
        vocabulary: [VocabularyEntry],
        preferences: CleanupPreferences
    ) async -> (cleaned: String, stats: CleanupResult) {
        let result = cleanupEngine.clean(
            rawTranscript: rawText,
            mode: mode,
            vocabulary: vocabulary,
            preferences: preferences
        )
        let polished = await enhancer.polish(
            cleanedText: result.cleanedText,
            mode: mode,
            enabled: preferences.useOnDeviceIntelligence
        )
        lastCleanupStats = result
        return (polished, result)
    }

    // MARK: - Rolling Audio Stream Management

    private func startRecognitionStream() async {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playAndRecord,
                mode: .measurement,
                options: [.duckOthers, .allowBluetoothHFP, .defaultToSpeaker, .mixWithOthers]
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
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }
            if !activeVocabulary.isEmpty {
                request.contextualStrings = activeVocabulary.map(\.replacement)
            }
            self.recognitionRequest = request

            let inputNode = audioEngine.inputNode
            inputNode.removeTap(onBus: 0)
            let format = inputNode.outputFormat(forBus: 0)

            let speechFilterEnabled = activePreferences.speechActivityFilter
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self, weak request] buffer, _ in
                request?.append(buffer)
                let (level, isSpeechLike) = Self.analyzeBuffer(buffer: buffer, useSpeechVAD: speechFilterEnabled)
                Task { @MainActor [weak self] in
                    guard let self, self.status == .listening else { return }
                    self.currentAudioLevel = Double(level)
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
                        self.lastCleanupStats = cleaned

                        let now = Date()
                        if now.timeIntervalSince(self.lastPartialBroadcastTime) > 0.25 {
                            self.lastPartialBroadcastTime = now
                            self.onLivePartialUpdate?(cleaned.cleanedText, self.currentAudioLevel)
                        }
                    }
                    if isFinal || errDesc != nil {
                        if self.status == .listening, self.isContinuousMeetingMode {
                            await self.rotateMeetingChunkIfNeeded(force: true)
                        } else if self.status == .listening, let errDesc, self.liveRawTranscript.isEmpty {
                            if !errDesc.lowercased().contains("cancel") {
                                self.status = .idle
                            }
                        }
                    }
                }
            }
        } catch {
            stopAudioHardwareOnly(keepSessionWarm: isFlowAudioSessionWarm)
            status = .error("Could not start microphone: \(error.localizedDescription)")
        }
        #endif
    }

    /// Rotates Apple's on-device recognition request every ~45 seconds during long meetings so
    /// multi-minute recordings never hit iOS's 60-second request limit while keeping audio strictly in RAM.
    private func rotateMeetingChunkIfNeeded(force: Bool = false) async {
        guard isContinuousMeetingMode, status == .listening else { return }
        let chunkAge = chunkStartedAt.map { Date().timeIntervalSince($0) } ?? 0
        guard force || chunkAge >= 45.0 else { return }

        let currentRaw = liveRawTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        if !currentRaw.isEmpty {
            let cleaned = cleanupEngine.clean(
                rawTranscript: currentRaw,
                mode: activeMode,
                vocabulary: activeVocabulary,
                preferences: activePreferences
            ).cleanedText
            if !cleaned.isEmpty {
                onChunkFinalized?(cleaned, elapsedSeconds)
            }
        }

        liveRawTranscript = ""
        liveCleanedTranscript = ""
        chunkStartedAt = Date()
        stopAudioHardwareOnly(keepSessionWarm: true)
        await startRecognitionStream()
    }

    private func startElapsedTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                await MainActor.run {
                    guard let self, let startedAt = self.startedAt, self.status == .listening else { return }
                    self.elapsedSeconds = max(0, Date().timeIntervalSince(startedAt) - self.accumulatedPausedDuration)
                    if self.isContinuousMeetingMode {
                        let chunkAge = self.chunkStartedAt.map { Date().timeIntervalSince($0) } ?? 0
                        if chunkAge >= 45.0 {
                            Task { await self.rotateMeetingChunkIfNeeded(force: true) }
                        }
                    }
                }
            }
        }
    }

    private func stopAudioHardwareOnly(keepSessionWarm: Bool) {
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
        if !keepSessionWarm {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        #endif
    }

    private func resetTransientState() {
        timerTask?.cancel()
        liveRawTranscript = ""
        liveCleanedTranscript = ""
        lastCleanupStats = nil
        speechDetectedInClip = false
        elapsedSeconds = 0
        accumulatedPausedDuration = 0
        pauseStartedAt = nil
        startedAt = nil
        chunkStartedAt = nil
        isContinuousMeetingMode = false
        waveformLevels = Array(repeating: 0.14, count: 13)
        status = .idle
    }

    private func pushWaveformSample(_ value: CGFloat) {
        var next = waveformLevels
        if next.count >= 13 { next.removeFirst() }
        next.append(value)
        waveformLevels = next
    }

    #if os(iOS)
    /// Generates an in-memory 1-second silent PCM WAV buffer (zero disk writes) to keep Flow
    /// Keyboard standby responsive in background without activating the microphone hardware.
    private func startSilentKeepAliveIfNeeded() {
        guard silentKeepAlivePlayer == nil else { return }
        let wavData = Self.makeSilentWAVData(durationSeconds: 1.0, sampleRate: 8000)
        if let player = try? AVAudioPlayer(data: wavData) {
            player.numberOfLoops = -1
            player.volume = 0.0
            player.prepareToPlay()
            player.play()
            silentKeepAlivePlayer = player
        }
    }

    private nonisolated static func makeSilentWAVData(durationSeconds: Double, sampleRate: UInt32) -> Data {
        let numSamples = UInt32(durationSeconds * Double(sampleRate))
        let dataSize = numSamples * 2
        var data = Data()
        data.append(contentsOf: "RIFF".utf8)
        var chunkSize = (36 + dataSize).littleEndian
        data.append(Data(bytes: &chunkSize, count: 4))
        data.append(contentsOf: "WAVEfmt ".utf8)
        var subchunk1: UInt32 = UInt32(16).littleEndian
        var audioFormat: UInt16 = UInt16(1).littleEndian
        var channels: UInt16 = UInt16(1).littleEndian
        var rate = sampleRate.littleEndian
        var byteRate = (sampleRate * 2).littleEndian
        var blockAlign: UInt16 = UInt16(2).littleEndian
        var bitsPerSample: UInt16 = UInt16(16).littleEndian
        data.append(Data(bytes: &subchunk1, count: 4))
        data.append(Data(bytes: &audioFormat, count: 2))
        data.append(Data(bytes: &channels, count: 2))
        data.append(Data(bytes: &rate, count: 4))
        data.append(Data(bytes: &byteRate, count: 4))
        data.append(Data(bytes: &blockAlign, count: 2))
        data.append(Data(bytes: &bitsPerSample, count: 2))
        data.append(contentsOf: "data".utf8)
        var subchunk2 = dataSize.littleEndian
        data.append(Data(bytes: &subchunk2, count: 4))
        data.append(Data(count: Int(dataSize)))
        return data
    }

    private nonisolated static func analyzeBuffer(buffer: AVAudioPCMBuffer, useSpeechVAD: Bool) -> (CGFloat, Bool) {
        guard let channelData = buffer.floatChannelData?[0] else { return (0.14, false) }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return (0.14, false) }

        var sumSquares: Float = 0
        var zeroCrossings = 0
        var previous: Float = 0

        for i in 0..<frameLength {
            let sample = channelData[i]
            let filtered = sample - 0.85 * previous
            sumSquares += filtered * filtered
            if (sample >= 0 && previous < 0) || (sample < 0 && previous >= 0) {
                zeroCrossings += 1
            }
            previous = sample
        }

        let rms = sqrt(sumSquares / Float(frameLength))
        let normalized = min(1.0, max(0.08, CGFloat(rms * 15.0)))
        if !useSpeechVAD {
            return (normalized, rms > 0.008)
        }
        let zcr = Float(zeroCrossings) / Float(frameLength)
        let isSpeechLike = rms > 0.012 && zcr > 0.015 && zcr < 0.35
        return (normalized, isSpeechLike)
    }
    #endif
}
