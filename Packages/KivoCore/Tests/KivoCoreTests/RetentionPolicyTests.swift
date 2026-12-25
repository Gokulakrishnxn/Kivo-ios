import Foundation
import Testing
@testable import KivoCore

@Suite("RetentionPolicyAndEncryptedStore")
struct RetentionPolicyTests {
    private func makeTempStore() -> (EncryptedLocalStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kivo-retention-\(UUID().uuidString)", isDirectory: true)
        let store = EncryptedLocalStore(baseDirectory: dir)
        return (store, dir)
    }

    @Test("Retains items younger than 30 days and purges items >= 30 days automatically")
    func enforcesExact30DayRetentionWindow() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let stillValidDate = now.addingTimeInterval(-(KivoConstants.retentionInterval - 60))
        let expiredDate = now.addingTimeInterval(-KivoConstants.retentionInterval)

        let validEntry = DictationEntry(
            rawText: "fresh note",
            cleanedText: "Fresh note.",
            mode: .standard,
            createdAt: stillValidDate
        )
        let expiredEntry = DictationEntry(
            rawText: "old note",
            cleanedText: "Old note.",
            mode: .standard,
            createdAt: expiredDate
        )

        store.saveHistory([validEntry, expiredEntry], asOf: stillValidDate)

        let validMeeting = MeetingNote(
            title: "Recent sync",
            createdAt: stillValidDate,
            segments: [MeetingSegment(timestampSeconds: 0, text: "Recent discussion.")]
        )
        let expiredMeeting = MeetingNote(
            title: "Month-old sync",
            createdAt: expiredDate,
            segments: [MeetingSegment(timestampSeconds: 0, text: "Expired discussion.")]
        )
        store.saveMeeting(validMeeting, asOf: stillValidDate)
        store.saveMeeting(expiredMeeting, asOf: stillValidDate)

        let report = store.purgeExpiredItems(now: now)
        #expect(report.purgedDictations == 1)
        #expect(report.purgedMeetings == 1)

        let remainingHistory = store.loadHistory(asOf: now)
        let remainingMeetings = store.loadMeetings(asOf: now)
        #expect(remainingHistory.map(\.id) == [validEntry.id])
        #expect(remainingMeetings.map(\.id) == [validMeeting.id])
    }

    @Test("Turning history off wipes stored dictations immediately")
    func turningHistoryOffDeletesHistory() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        store.appendDictation(DictationEntry(rawText: "hello", cleanedText: "Hello.", mode: .standard))
        #expect(store.loadHistory().count == 1)

        var prefs = store.loadPreferences()
        prefs.saveHistory30Days = false
        store.savePreferences(prefs)

        #expect(store.loadHistory().isEmpty)
    }

    @Test("Storage directory is excluded from cloud backup and wipeAllData shreds everything")
    func backupExclusionAndFullWipe() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        #expect(store.isDirectoryExcludedFromBackup())

        store.appendDictation(DictationEntry(rawText: "test", cleanedText: "Test.", mode: .standard))
        store.saveMeeting(MeetingNote(title: "Design review"))
        store.wipeAllData()

        #expect(store.loadHistory().isEmpty)
        #expect(store.loadMeetings().isEmpty)
    }
}
