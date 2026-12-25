import CryptoKit
import Foundation
import Testing
@testable import KivoCore

@Suite("SubscriptionEngineAndIntegrity")
struct SubscriptionAndIntegrityTests {
    @Test("Plan pricing and feature entitlements match Pro ($3), Plus ($6), and Lifetime ($40)")
    func planPricingAndEntitlements() {
        #expect(KivoPlanTier.pro.priceHeadline == "$3")
        #expect(KivoPlanTier.plus.priceHeadline == "$6")
        #expect(KivoPlanTier.lifetime.priceHeadline == "$40")

        #expect(!KivoPlanTier.free.canUseFlowKeyboard)
        #expect(!KivoPlanTier.free.canUseMeetingNotes)
        #expect(!KivoPlanTier.free.canUseLocalPeerSync)

        #expect(KivoPlanTier.pro.canUseFlowKeyboard)
        #expect(KivoPlanTier.pro.canUseAllFormattingModes)
        #expect(!KivoPlanTier.pro.canUseMeetingNotes)
        #expect(!KivoPlanTier.pro.canUseLocalPeerSync)
        #expect(KivoPlanTier.pro.engineTier == .compact)

        #expect(KivoPlanTier.plus.canUseFlowKeyboard)
        #expect(KivoPlanTier.plus.canUseMeetingNotes)
        #expect(KivoPlanTier.plus.canUseLocalPeerSync)
        #expect(KivoPlanTier.plus.engineTier == .precision)

        #expect(KivoPlanTier.lifetime.canUseFlowKeyboard)
        #expect(KivoPlanTier.lifetime.canUseMeetingNotes)
        #expect(KivoPlanTier.lifetime.canUseLocalPeerSync)
        #expect(KivoPlanTier.lifetime.engineTier == .precision)
    }

    @Test("Tier precedence prioritizes Lifetime > Plus > Pro > Free")
    func tierPrecedence() {
        #expect(SubscriptionManager.higherTier(.free, .pro) == .pro)
        #expect(SubscriptionManager.higherTier(.pro, .plus) == .plus)
        #expect(SubscriptionManager.higherTier(.plus, .lifetime) == .lifetime)
        #expect(SubscriptionManager.higherTier(.lifetime, .pro) == .lifetime)
    }

    @Test("Engine tiers use strictly Kivo-branded labels")
    func engineBrandingUsesKivoNamesOnly() {
        for tier in KivoEngineTier.allCases {
            #expect(tier.displayName.hasPrefix("Kivo "))
            #expect(tier.pinnedSHA256.count == 64)
        }
        #expect(KivoEngineTier.compact.displayName == "Kivo Compact")
        #expect(KivoEngineTier.precision.displayName == "Kivo Precision")
    }

    @Test("SHA-256 verification detects valid and tampered model payloads")
    func sha256Verification() {
        let payload = Data("kivo-on-device-speech-payload".utf8)
        let validDigest = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        let wrongDigest = String(repeating: "0", count: 64)

        #expect(CoreMLSpeechModelManager.verifySHA256(data: payload, expectedHex: validDigest))
        #expect(!CoreMLSpeechModelManager.verifySHA256(data: payload, expectedHex: wrongDigest))
    }

    @Test("FlowSessionBridge persists and reads bridge state cleanly")
    func flowBridgeRoundTrip() {
        let suite = "space.trykivo.ios.test.\(UUID().uuidString)"
        let bridge = FlowSessionBridge(suiteName: suite)
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let state = FlowBridgeState(
            isSessionWarm: true,
            isRecording: true,
            activeMode: .email,
            activePlan: .plus,
            pendingText: "Hi Maya,\n\nThe notes are ready."
        )
        bridge.writeState(state, notify: nil)
        let restored = bridge.readState()
        #expect(restored.isSessionWarm)
        #expect(restored.isRecording)
        #expect(restored.activeMode == .email)
        #expect(restored.activePlan == .plus)
        #expect(restored.pendingText == state.pendingText)

        bridge.publishLivePartial("Testing live partial", audioLevel: 0.72)
        let partialState = bridge.readState()
        #expect(partialState.livePartialText == "Testing live partial")
        #expect(partialState.audioLevel == 0.72)

        let snippet = FlowHistorySnippet(modeTitle: "Message", text: "See you at 3")
        bridge.publishCleanedText("See you at 3", mode: .message, recentSnippets: [snippet])
        let afterInsert = bridge.readState()
        #expect(afterInsert.livePartialText.isEmpty)
        #expect(afterInsert.recentSnippets.count == 1)
        #expect(afterInsert.recentSnippets.first?.text == "See you at 3")
    }

    @Test("EncryptedLocalStore tracks real local vault byte size accurately")
    func vaultByteSizeAccounting() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kivo-bytes-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = EncryptedLocalStore(baseDirectory: dir)
        store.appendDictation(DictationEntry(rawText: "um test", cleanedText: "Test.", mode: .standard))
        let beforeWipe = store.localVaultByteSize()
        #expect(beforeWipe > 0)

        store.wipeAllData()
        let afterWipe = store.localVaultByteSize()
        #expect(afterWipe < beforeWipe)
    }
}
