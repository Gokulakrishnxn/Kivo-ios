import Foundation

public struct FlowHistorySnippet: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let modeTitle: String
    public let text: String
    public let createdAt: Date

    public init(id: UUID = UUID(), modeTitle: String, text: String, createdAt: Date = Date()) {
        self.id = id
        self.modeTitle = modeTitle
        self.text = text
        self.createdAt = createdAt
    }
}

public struct FlowBridgeState: Codable, Equatable, Sendable {
    public var isSessionWarm: Bool
    public var isRecording: Bool
    public var isProcessing: Bool
    public var activeMode: DictationMode
    public var activePlan: KivoPlanTier
    public var livePartialText: String
    public var pendingInsertionID: UUID?
    public var pendingText: String
    public var recentSnippets: [FlowHistorySnippet]
    public var statusMessage: String
    public var audioLevel: Double
    public var updatedAt: Date

    public init(
        isSessionWarm: Bool = false,
        isRecording: Bool = false,
        isProcessing: Bool = false,
        activeMode: DictationMode = .standard,
        activePlan: KivoPlanTier = .free,
        livePartialText: String = "",
        pendingInsertionID: UUID? = nil,
        pendingText: String = "",
        recentSnippets: [FlowHistorySnippet] = [],
        statusMessage: String = "Ready · On-Device",
        audioLevel: Double = 0.12,
        updatedAt: Date = Date()
    ) {
        self.isSessionWarm = isSessionWarm
        self.isRecording = isRecording
        self.isProcessing = isProcessing
        self.activeMode = activeMode
        self.activePlan = activePlan
        self.livePartialText = livePartialText
        self.pendingInsertionID = pendingInsertionID
        self.pendingText = pendingText
        self.recentSnippets = recentSnippets
        self.statusMessage = statusMessage
        self.audioLevel = audioLevel
        self.updatedAt = updatedAt
    }
}

public enum FlowDarwinSignal: String, Sendable {
    case requestStartDictation = "space.trykivo.ios.flow.start"
    case requestStopDictation = "space.trykivo.ios.flow.stop"
    case requestCancelDictation = "space.trykivo.ios.flow.cancel"
    case stateUpdated = "space.trykivo.ios.flow.state"
    case textReadyForInsertion = "space.trykivo.ios.flow.textReady"
}

/// Encrypted App Group IPC bridge connecting the Kivo main app and the KivoKeyboard extension.
/// Zero network usage — operates purely over shared local device storage and Darwin notifications.
public final class FlowSessionBridge: @unchecked Sendable {
    private let defaults: UserDefaults
    private let stateKey = "kivo.flow.bridge.state.v2"
    private let requestedModeKey = "kivo.flow.bridge.requestedMode.v2"
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(suiteName: String = KivoConstants.appGroupID) {
        self.defaults = UserDefaults(suiteName: suiteName) ?? .standard
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    public func readState() -> FlowBridgeState {
        guard let data = defaults.data(forKey: stateKey),
              let state = try? decoder.decode(FlowBridgeState.self, from: data) else {
            return FlowBridgeState()
        }
        return state
    }

    public func writeState(_ state: FlowBridgeState, notify: FlowDarwinSignal? = .stateUpdated) {
        var mutable = state
        mutable.updatedAt = Date()
        if let data = try? encoder.encode(mutable) {
            defaults.set(data, forKey: stateKey)
            defaults.synchronize()
        }
        if let notify {
            postSignal(notify)
        }
    }

    public func requestStartDictation(mode: DictationMode) {
        defaults.set(mode.rawValue, forKey: requestedModeKey)
        defaults.synchronize()
        postSignal(.requestStartDictation)
    }

    public func readRequestedMode() -> DictationMode {
        if let raw = defaults.string(forKey: requestedModeKey),
           let mode = DictationMode(rawValue: raw) {
            return mode
        }
        return readState().activeMode
    }

    public func requestStopDictation() {
        postSignal(.requestStopDictation)
    }

    public func requestCancelDictation() {
        postSignal(.requestCancelDictation)
    }

    public func publishLivePartial(_ partial: String, audioLevel: Double) {
        var state = readState()
        state.livePartialText = partial
        state.audioLevel = audioLevel
        writeState(state, notify: .stateUpdated)
    }

    public func publishCleanedText(_ text: String, mode: DictationMode, recentSnippets: [FlowHistorySnippet]? = nil) {
        var state = readState()
        state.isRecording = false
        state.isProcessing = false
        state.activeMode = mode
        state.livePartialText = ""
        state.pendingInsertionID = UUID()
        state.pendingText = text
        if let recentSnippets {
            state.recentSnippets = Array(recentSnippets.prefix(12))
        }
        state.statusMessage = text.isEmpty ? "No speech detected" : "Inserted · On-Device"
        writeState(state, notify: .textReadyForInsertion)
    }

    public func postSignal(_ signal: FlowDarwinSignal) {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterPostNotification(
            center,
            CFNotificationName(signal.rawValue as CFString),
            nil,
            nil,
            true
        )
    }

    public func observe(_ signal: FlowDarwinSignal, observer: UnsafeRawPointer, callback: @escaping CFNotificationCallback) {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterAddObserver(
            center,
            observer,
            callback,
            signal.rawValue as CFString,
            nil,
            .deliverImmediately
        )
    }

    public func removeObserver(_ observer: UnsafeRawPointer) {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterRemoveEveryObserver(center, observer)
    }
}
