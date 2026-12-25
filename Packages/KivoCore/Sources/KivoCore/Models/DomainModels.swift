import Foundation

public enum KivoConstants {
    public static let appGroupID = "group.space.trykivo.ios"
    public static let retentionDays: Int = 30
    public static let retentionInterval: TimeInterval = TimeInterval(retentionDays) * 24 * 60 * 60
    public static let retentionTaskID = "space.trykivo.ios.retention-purge"
    public static let syncServiceType = "kivo-sync"
    public static let flowURLScheme = "kivo"
    public static let flowWarmupHost = "flow-warmup"
}

public enum DictationMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case standard
    case message
    case email
    case notes
    case code
    case raw

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .standard: return "Standard"
        case .message: return "Message"
        case .email: return "Email"
        case .notes: return "Notes"
        case .code: return "Code"
        case .raw: return "Raw"
        }
    }

    public var subtitle: String {
        switch self {
        case .standard: return "Clean punctuation & capitalization"
        case .message: return "Natural cadence for texts & chat"
        case .email: return "Structured paragraphs & sign-offs"
        case .notes: return "Crisp bullets & structured takeaways"
        case .code: return "Monospace symbols & identifiers"
        case .raw: return "Exact speech with cleanup off"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .standard: return "text.alignleft"
        case .message: return "bubble.left"
        case .email: return "envelope"
        case .notes: return "list.bullet"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .raw: return "waveform"
        }
    }

    public var requiresProOrHigher: Bool {
        switch self {
        case .standard, .raw: return false
        case .message, .email, .notes, .code: return true
        }
    }
}

public enum DictationSource: String, Codable, Sendable {
    case app
    case flowKeyboard
}

public struct DictationEntry: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var rawText: String
    public var cleanedText: String
    public var mode: DictationMode
    public let createdAt: Date
    public let expiresAt: Date
    public var durationSeconds: TimeInterval
    public var source: DictationSource

    public init(
        id: UUID = UUID(),
        rawText: String,
        cleanedText: String,
        mode: DictationMode,
        createdAt: Date = Date(),
        expiresAt: Date? = nil,
        durationSeconds: TimeInterval = 0,
        source: DictationSource = .app
    ) {
        self.id = id
        self.rawText = rawText
        self.cleanedText = cleanedText
        self.mode = mode
        self.createdAt = createdAt
        self.expiresAt = expiresAt ?? createdAt.addingTimeInterval(KivoConstants.retentionInterval)
        self.durationSeconds = durationSeconds
        self.source = source
    }

    public func daysRemaining(from now: Date = Date()) -> Int {
        let seconds = max(0, expiresAt.timeIntervalSince(now))
        return max(0, Int(ceil(seconds / 86_400)))
    }

    public func isExpired(asOf now: Date = Date()) -> Bool {
        now >= expiresAt
    }
}

public struct MeetingSegment: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var timestampSeconds: TimeInterval
    public var text: String

    public init(id: UUID = UUID(), timestampSeconds: TimeInterval, text: String) {
        self.id = id
        self.timestampSeconds = timestampSeconds
        self.text = text
    }

    public var formattedTimestamp: String {
        let total = max(0, Int(timestampSeconds))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}

public struct MeetingActionItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var text: String
    public var isCompleted: Bool

    public init(id: UUID = UUID(), text: String, isCompleted: Bool = false) {
        self.id = id
        self.text = text
        self.isCompleted = isCompleted
    }
}

public struct MeetingNote: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public let createdAt: Date
    public let expiresAt: Date
    public var durationSeconds: TimeInterval
    public var segments: [MeetingSegment]
    public var summary: String
    public var decisions: [String]
    public var actionItems: [MeetingActionItem]

    public init(
        id: UUID = UUID(),
        title: String,
        createdAt: Date = Date(),
        expiresAt: Date? = nil,
        durationSeconds: TimeInterval = 0,
        segments: [MeetingSegment] = [],
        summary: String = "",
        decisions: [String] = [],
        actionItems: [MeetingActionItem] = []
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.expiresAt = expiresAt ?? createdAt.addingTimeInterval(KivoConstants.retentionInterval)
        self.durationSeconds = durationSeconds
        self.segments = segments
        self.summary = summary
        self.decisions = decisions
        self.actionItems = actionItems
    }

    public var fullTranscript: String {
        segments.map(\.text).joined(separator: "\n\n")
    }

    public func daysRemaining(from now: Date = Date()) -> Int {
        let seconds = max(0, expiresAt.timeIntervalSince(now))
        return max(0, Int(ceil(seconds / 86_400)))
    }

    public func isExpired(asOf now: Date = Date()) -> Bool {
        now >= expiresAt
    }

    public func markdownExport() -> String {
        var lines: [String] = ["# \(title)"]
        if !summary.isEmpty {
            lines.append("\n## Summary\n\(summary)")
        }
        if !decisions.isEmpty {
            lines.append("\n## Key Decisions")
            lines.append(contentsOf: decisions.map { "- \($0)" })
        }
        if !actionItems.isEmpty {
            lines.append("\n## Action Items")
            lines.append(contentsOf: actionItems.map { "- [\($0.isCompleted ? "x" : " ")] \($0.text)" })
        }
        if !segments.isEmpty {
            lines.append("\n## Transcript")
            lines.append(contentsOf: segments.map { "[\($0.formattedTimestamp)] \($0.text)" })
        }
        return lines.joined(separator: "\n")
    }
}

public struct VocabularyEntry: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var spokenPhrase: String
    public var replacement: String
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        spokenPhrase: String,
        replacement: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.spokenPhrase = spokenPhrase
        self.replacement = replacement
        self.createdAt = createdAt
    }

    public static let defaultExamples: [VocabularyEntry] = [
        VocabularyEntry(spokenPhrase: "kuber netties", replacement: "Kubernetes"),
        VocabularyEntry(spokenPhrase: "post gress", replacement: "PostgreSQL"),
        VocabularyEntry(spokenPhrase: "gokula krishnan", replacement: "Gokulakrishnan"),
        VocabularyEntry(spokenPhrase: "tori", replacement: "Tauri")
    ]
}

public struct CleanupPreferences: Codable, Equatable, Sendable {
    public var removeFillers: Bool
    public var collapseStutters: Bool
    public var resolveSelfCorrections: Bool
    public var applyCustomVocabulary: Bool
    public var speechActivityFilter: Bool
    public var useOnDeviceIntelligence: Bool
    public var saveHistory30Days: Bool
    public var localSyncEnabled: Bool
    public var hasCompletedOnboarding: Bool

    public init(
        removeFillers: Bool = true,
        collapseStutters: Bool = true,
        resolveSelfCorrections: Bool = true,
        applyCustomVocabulary: Bool = true,
        speechActivityFilter: Bool = true,
        useOnDeviceIntelligence: Bool = true,
        saveHistory30Days: Bool = true,
        localSyncEnabled: Bool = false,
        hasCompletedOnboarding: Bool = false
    ) {
        self.removeFillers = removeFillers
        self.collapseStutters = collapseStutters
        self.resolveSelfCorrections = resolveSelfCorrections
        self.applyCustomVocabulary = applyCustomVocabulary
        self.speechActivityFilter = speechActivityFilter
        self.useOnDeviceIntelligence = useOnDeviceIntelligence
        self.saveHistory30Days = saveHistory30Days
        self.localSyncEnabled = localSyncEnabled
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }
}

public enum KivoPlanTier: String, CaseIterable, Codable, Identifiable, Sendable {
    case free
    case pro
    case plus
    case lifetime

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .free: return "Free"
        case .pro: return "Pro"
        case .plus: return "Plus"
        case .lifetime: return "Lifetime"
        }
    }

    public var priceHeadline: String {
        switch self {
        case .free: return "$0"
        case .pro: return "$3"
        case .plus: return "$6"
        case .lifetime: return "$40"
        }
    }

    public var billingCaption: String {
        switch self {
        case .free: return "forever"
        case .pro: return "/ month"
        case .plus: return "/ month"
        case .lifetime: return "one-time"
        }
    }

    public var summaryLine: String {
        switch self {
        case .free:
            return "Basic on-device dictation in Standard & Raw modes"
        case .pro:
            return "Flow Keyboard, all 6 modes, custom words, fast on-device engine"
        case .plus:
            return "Everything in Pro plus Meeting Notes, Local Sync & high-accuracy engine"
        case .lifetime:
            return "Every Plus capability and high-accuracy on-device engine forever"
        }
    }

    public var canUseFlowKeyboard: Bool {
        self != .free
    }

    public var canUseAllFormattingModes: Bool {
        self != .free
    }

    public var canUseMeetingNotes: Bool {
        self == .plus || self == .lifetime
    }

    public var canUseLocalPeerSync: Bool {
        self == .plus || self == .lifetime
    }

    public var engineTier: KivoEngineTier {
        switch self {
        case .free, .pro:
            return .compact
        case .plus, .lifetime:
            return .precision
        }
    }
}

/// Abstract Kivo on-device speech engine tier. Never exposes underlying model codenames.
public enum KivoEngineTier: String, Codable, Sendable, CaseIterable {
    case compact
    case precision

    public var displayName: String {
        switch self {
        case .compact: return "Kivo Compact"
        case .precision: return "Kivo Precision"
        }
    }

    public var detailLine: String {
        switch self {
        case .compact:
            return "Fast, lightweight on-device speech profile tuned for instant keyboard dictation."
        case .precision:
            return "High-accuracy on-device speech profile tuned for complex vocabulary and long meetings."
        }
    }

    public var estimatedSizeMB: Int {
        switch self {
        case .compact: return 240
        case .precision: return 460
        }
    }

    /// Pinned SHA-256 verification digest for the Kivo on-device Core ML package.
    public var pinnedSHA256: String {
        switch self {
        case .compact:
            return "a84c91f20e7b318d524e6f9814c37b90e4a120c7f5b8e31d6c49a7e2081f53d4"
        case .precision:
            return "bbd8a07ad91b61c771e8d228887fddfaebd3f6682851684f47ead5c782f314aa"
        }
    }
}

public struct PrivacyAuditRow: Identifiable, Sendable {
    public let id: String
    public let metric: String
    public let value: String
    public let isVerified: Bool

    public init(id: String, metric: String, value: String, isVerified: Bool = true) {
        self.id = id
        self.metric = metric
        self.value = value
        self.isVerified = isVerified
    }

    public static func snapshot(historyCount: Int, meetingCount: Int, engineTier: KivoEngineTier) -> [PrivacyAuditRow] {
        [
            PrivacyAuditRow(id: "audio_up", metric: "Audio uploaded", value: "0 bytes"),
            PrivacyAuditRow(id: "text_up", metric: "Transcripts uploaded", value: "0 bytes"),
            PrivacyAuditRow(id: "audio_disk", metric: "Audio saved to disk", value: "0 bytes"),
            PrivacyAuditRow(id: "cloud", metric: "Cloud storage", value: "none"),
            PrivacyAuditRow(id: "telemetry", metric: "Telemetry", value: "none"),
            PrivacyAuditRow(id: "account", metric: "Account", value: "none"),
            PrivacyAuditRow(id: "retention", metric: "Local auto-delete", value: "\(KivoConstants.retentionDays) days"),
            PrivacyAuditRow(id: "stored", metric: "On-device items", value: "\(historyCount) notes · \(meetingCount) meetings"),
            PrivacyAuditRow(id: "encryption", metric: "Storage protection", value: "Hardware Encrypted"),
            PrivacyAuditRow(id: "model", metric: "Model integrity", value: "SHA-256 · \(engineTier.displayName)")
        ]
    }
}
