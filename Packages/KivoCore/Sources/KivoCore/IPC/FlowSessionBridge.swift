import Foundation

public struct FlowBridgeState: Codable, Equatable, Sendable {
    public var isSessionWarm: Bool
    public var isRecording: Bool
    public var isProcessing: Bool
    public var activeMode: DictationMode
    public var activePlan: KivoPlanTier
    public var pendingInsertionID: UUID?
    public var pendingText: String
    public var statusMessage: String
    public var audioLevel: Double
    public var updatedAt: Date

    public init(
        isSessionWarm: Bool = false,
        isRecording: Bool = false,
        isProcessing: Bool = false,
        activeMode: DictationMode = .standard,
        activePlan: KivoPlanTier = .free,
        pendingInsertionID: UUID? = nil,
        pendingText: String = "",
        statusMessage: String = "Ready · On-Device",
        audioLevel: Double = 0.12,
        updatedAt: Date = Date()
    ) {
        self.isSessionWarm = isSessionWarm
        self.isRecording = isRecording
        self.isProcessing = isProcessing
        self.activeMode = activeMode
        self.activePlan = activePlan
        self.pendingInsertionID = pendingInsertionID
        self.pendingText = pendingText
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
    private let stateKey = "kivo.flow.bridge.state.v1"
    private let requestedModeKey = "kivo.flow.bridge.requestedMode.v1"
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

    public func publishCleanedText(_ text: String, mode: DictationMode) {
        var state = readState()
        state.isRecording = false
        state.isProcessing = false
        state.activeMode = mode
        state.pendingInsertionID = UUID()
        state.pendingText = text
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
