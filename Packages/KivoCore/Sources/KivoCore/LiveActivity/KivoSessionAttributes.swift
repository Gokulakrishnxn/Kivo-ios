#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import Foundation

public struct KivoSessionAttributes: ActivityAttributes, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public var modeTitle: String
        public var isListening: Bool
        public var statusText: String
        public var startedAt: Date
        public var audioLevel: Double

        public init(
            modeTitle: String,
            isListening: Bool,
            statusText: String,
            startedAt: Date = Date(),
            audioLevel: Double = 0.2
        ) {
            self.modeTitle = modeTitle
            self.isListening = isListening
            self.statusText = statusText
            self.startedAt = startedAt
            self.audioLevel = audioLevel
        }
    }

    public var sessionKind: String

    public init(sessionKind: String) {
        self.sessionKind = sessionKind
    }
}
#endif
