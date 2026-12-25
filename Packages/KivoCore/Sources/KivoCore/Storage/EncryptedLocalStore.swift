import Foundation

public struct RetentionPurgeReport: Equatable, Sendable {
    public let purgedDictations: Int
    public let purgedMeetings: Int
    public let executedAt: Date

    public init(purgedDictations: Int, purgedMeetings: Int, executedAt: Date = Date()) {
        self.purgedDictations = purgedDictations
        self.purgedMeetings = purgedMeetings
        self.executedAt = executedAt
    }

    public var totalPurged: Int {
        purgedDictations + purgedMeetings
    }
}

/// Strict on-device local store with hardware file protection, iCloud Backup exclusion,
/// and mandatory 30-day automatic deletion for dictation history and meeting notes.
public final class EncryptedLocalStore: @unchecked Sendable {
    public let storageDirectory: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let queue = DispatchQueue(label: "space.trykivo.ios.encrypted-store", qos: .userInitiated)

    private var historyURL: URL { storageDirectory.appendingPathComponent("history.json") }
    private var meetingsURL: URL { storageDirectory.appendingPathComponent("meetings.json") }
    private var vocabularyURL: URL { storageDirectory.appendingPathComponent("vocabulary.json") }
    private var preferencesURL: URL { storageDirectory.appendingPathComponent("preferences.json") }

    public init(baseDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let resolvedBase: URL
        if let baseDirectory {
            resolvedBase = baseDirectory
        } else if let groupURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: KivoConstants.appGroupID) {
            resolvedBase = groupURL.appendingPathComponent("KivoVault", isDirectory: true)
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            resolvedBase = appSupport.appendingPathComponent("KivoVault", isDirectory: true)
        }
        self.storageDirectory = resolvedBase

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        ensureProtectedDirectory()
    }

    private func ensureProtectedDirectory() {
        var dirURL = storageDirectory
        if !fileManager.fileExists(atPath: dirURL.path) {
            try? fileManager.createDirectory(at: dirURL, withIntermediateDirectories: true)
        }
        // Strictly exclude from iCloud Backup so zero data ever leaves the device.
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? dirURL.setResourceValues(resourceValues)
    }

    public func isDirectoryExcludedFromBackup() -> Bool {
        let values = try? storageDirectory.resourceValues(forKeys: [.isExcludedFromBackupKey])
        return values?.isExcludedFromBackup ?? false
    }

    // MARK: - Strict 30-Day Retention Purge

    @discardableResult
    public func purgeExpiredItems(now: Date = Date()) -> RetentionPurgeReport {
        queue.sync {
            let existingHistory: [DictationEntry] = readUnsafe(from: historyURL) ?? []
            let keptHistory = existingHistory.filter { !$0.isExpired(asOf: now) }
            let purgedHistoryCount = existingHistory.count - keptHistory.count
            if purgedHistoryCount > 0 {
                writeUnsafe(keptHistory, to: historyURL)
            }

            let existingMeetings: [MeetingNote] = readUnsafe(from: meetingsURL) ?? []
            let keptMeetings = existingMeetings.filter { !$0.isExpired(asOf: now) }
            let purgedMeetingsCount = existingMeetings.count - keptMeetings.count
            if purgedMeetingsCount > 0 {
                writeUnsafe(keptMeetings, to: meetingsURL)
            }

            return RetentionPurgeReport(
                purgedDictations: purgedHistoryCount,
                purgedMeetings: purgedMeetingsCount,
                executedAt: now
            )
        }
    }

    // MARK: - History

    public func loadHistory(asOf now: Date = Date()) -> [DictationEntry] {
        queue.sync {
            let entries: [DictationEntry] = readUnsafe(from: historyURL) ?? []
            let valid = entries.filter { !$0.isExpired(asOf: now) }
            if valid.count != entries.count {
                writeUnsafe(valid, to: historyURL)
            }
            return valid.sorted { $0.createdAt > $1.createdAt }
        }
    }

    public func saveHistory(_ entries: [DictationEntry], asOf now: Date = Date()) {
        queue.sync {
            let valid = entries.filter { !$0.isExpired(asOf: now) }
            writeUnsafe(valid, to: historyURL)
        }
    }

    public func appendDictation(_ entry: DictationEntry, asOf now: Date = Date()) {
        queue.sync {
            var current: [DictationEntry] = (readUnsafe(from: historyURL) ?? []).filter { !$0.isExpired(asOf: now) }
            if !entry.isExpired(asOf: now) {
                current.removeAll { $0.id == entry.id }
                current.insert(entry, at: 0)
            }
            writeUnsafe(current, to: historyURL)
        }
    }

    public func deleteDictation(id: UUID) {
        queue.sync {
            var current: [DictationEntry] = readUnsafe(from: historyURL) ?? []
            current.removeAll { $0.id == id }
            writeUnsafe(current, to: historyURL)
        }
    }

    public func deleteAllHistory() {
        queue.sync {
            try? fileManager.removeItem(at: historyURL)
        }
    }

    // MARK: - Meeting Notes

    public func loadMeetings(asOf now: Date = Date()) -> [MeetingNote] {
        queue.sync {
            let entries: [MeetingNote] = readUnsafe(from: meetingsURL) ?? []
            let valid = entries.filter { !$0.isExpired(asOf: now) }
            if valid.count != entries.count {
                writeUnsafe(valid, to: meetingsURL)
            }
            return valid.sorted { $0.createdAt > $1.createdAt }
        }
    }

    public func saveMeeting(_ note: MeetingNote, asOf now: Date = Date()) {
        queue.sync {
            var current: [MeetingNote] = (readUnsafe(from: meetingsURL) ?? []).filter { !$0.isExpired(asOf: now) }
            if !note.isExpired(asOf: now) {
                current.removeAll { $0.id == note.id }
                current.insert(note, at: 0)
            }
            writeUnsafe(current, to: meetingsURL)
        }
    }

    public func deleteMeeting(id: UUID) {
        queue.sync {
            var current: [MeetingNote] = readUnsafe(from: meetingsURL) ?? []
            current.removeAll { $0.id == id }
            writeUnsafe(current, to: meetingsURL)
        }
    }

    // MARK: - Vocabulary

    public func loadVocabulary() -> [VocabularyEntry] {
        queue.sync {
            if let existing: [VocabularyEntry] = readUnsafe(from: vocabularyURL) {
                return existing
            }
            let defaults = VocabularyEntry.defaultExamples
            writeUnsafe(defaults, to: vocabularyURL)
            return defaults
        }
    }

    public func saveVocabulary(_ entries: [VocabularyEntry]) {
        queue.sync {
            writeUnsafe(entries, to: vocabularyURL)
        }
    }

    // MARK: - Preferences

    public func loadPreferences() -> CleanupPreferences {
        queue.sync {
            readUnsafe(from: preferencesURL) ?? CleanupPreferences()
        }
    }

    public func savePreferences(_ prefs: CleanupPreferences) {
        queue.sync {
            writeUnsafe(prefs, to: preferencesURL)
            if !prefs.saveHistory30Days {
                try? fileManager.removeItem(at: historyURL)
            }
        }
    }

    // MARK: - Instant Full Wipe

    public func wipeAllData() {
        queue.sync {
            for url in [historyURL, meetingsURL] {
                try? fileManager.removeItem(at: url)
            }
        }
    }

    /// Computes actual bytes currently occupied by local encrypted JSON files (excluding any audio since 0 B audio is ever written).
    public func localVaultByteSize() -> Int64 {
        queue.sync {
            var total: Int64 = 0
            for url in [historyURL, meetingsURL, vocabularyURL, preferencesURL] {
                if let attrs = try? fileManager.attributesOfItem(atPath: url.path),
                   let size = attrs[.size] as? NSNumber {
                    total += size.int64Value
                }
            }
            return total
        }
    }

    // MARK: - Private File I/O

    private func readUnsafe<T: Decodable>(from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(T.self, from: data)
    }

    private func writeUnsafe<T: Encodable>(_ value: T, to url: URL) {
        ensureProtectedDirectory()
        guard let data = try? encoder.encode(value) else { return }
        #if os(iOS)
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try? data.write(to: url, options: [.atomic])
        #endif
        var fileURL = url
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? fileURL.setResourceValues(resourceValues)
    }
}
