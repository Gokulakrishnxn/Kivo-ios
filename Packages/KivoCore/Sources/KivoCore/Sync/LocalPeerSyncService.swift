import Foundation
import Observation
#if canImport(MultipeerConnectivity) && os(iOS)
@preconcurrency import MultipeerConnectivity
import UIKit
#endif

public struct DiscoveredPeer: Identifiable, Equatable, Sendable {
    public let id: String
    public let displayName: String
    public var isConnected: Bool

    public init(id: String, displayName: String, isConnected: Bool = false) {
        self.id = id
        self.displayName = displayName
        self.isConnected = isConnected
    }
}

public struct LocalSyncEnvelope: Codable, Sendable {
    public let sentAt: Date
    public let senderName: String
    public let vocabulary: [VocabularyEntry]
    public let recentDictations: [DictationEntry]
    public let recentMeetings: [MeetingNote]

    public init(
        sentAt: Date = Date(),
        senderName: String,
        vocabulary: [VocabularyEntry],
        recentDictations: [DictationEntry],
        recentMeetings: [MeetingNote]
    ) {
        self.sentAt = sentAt
        self.senderName = senderName
        self.vocabulary = vocabulary
        self.recentDictations = recentDictations
        self.recentMeetings = recentMeetings
    }
}

/// Zero-cloud encrypted peer-to-peer local Wi-Fi / Bonjour sync service.
/// Never touches any remote server; synced items preserve their original 30-day auto-delete expiry.
@MainActor
@Observable
public final class LocalPeerSyncService: NSObject {
    public private(set) var isDiscovering: Bool = false
    public private(set) var discoveredPeers: [DiscoveredPeer] = []
    public private(set) var connectedPeerNames: [String] = []
    public private(set) var lastSyncDate: Date?
    public private(set) var statusMessage: String = "Off · Strictly local to this iPhone"
    public private(set) var pendingPairingPeerName: String?
    public private(set) var pairingCode: String = ""

    public var onReceiveEnvelope: ((LocalSyncEnvelope) -> Void)?

    #if canImport(MultipeerConnectivity) && os(iOS)
    private var localPeerID: MCPeerID?
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var peerMap: [String: MCPeerID] = [:]
    private var pendingInvitationHandler: ((Bool, MCSession?) -> Void)?
    #endif

    public override init() {
        super.init()
    }

    public func startDiscovery() {
        #if canImport(MultipeerConnectivity) && os(iOS)
        guard !isDiscovering else { return }
        let deviceName = UIDevice.current.name
        let peerID = MCPeerID(displayName: deviceName)
        let mcSession = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        mcSession.delegate = self

        let adv = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: ["app": "kivo"], serviceType: KivoConstants.syncServiceType)
        adv.delegate = self
        adv.startAdvertisingPeer()

        let brw = MCNearbyServiceBrowser(peer: peerID, serviceType: KivoConstants.syncServiceType)
        brw.delegate = self
        brw.startBrowsingForPeers()

        localPeerID = peerID
        session = mcSession
        advertiser = adv
        browser = brw
        isDiscovering = true
        statusMessage = "Listening on local Wi-Fi · TLS Encrypted"
        #else
        isDiscovering = true
        statusMessage = "Local peer discovery active"
        #endif
    }

    public func stopDiscovery() {
        #if canImport(MultipeerConnectivity) && os(iOS)
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil
        browser = nil
        session = nil
        peerMap.removeAll()
        pendingInvitationHandler = nil
        #endif
        isDiscovering = false
        discoveredPeers = []
        connectedPeerNames = []
        pendingPairingPeerName = nil
        pairingCode = ""
        statusMessage = "Off · Strictly local to this iPhone"
    }

    public func invitePeer(id: String) {
        #if canImport(MultipeerConnectivity) && os(iOS)
        guard let target = peerMap[id], let session, let browser else { return }
        let code = String(format: "%06d", Int.random(in: 100_000...999_999))
        pairingCode = code
        let context = Data(code.utf8)
        browser.invitePeer(target, to: session, withContext: context, timeout: 25)
        statusMessage = "Pairing code \(code) sent to \(target.displayName)"
        #endif
    }

    public func respondToInvitation(accept: Bool) {
        #if canImport(MultipeerConnectivity) && os(iOS)
        pendingInvitationHandler?(accept, accept ? session : nil)
        pendingInvitationHandler = nil
        pendingPairingPeerName = nil
        statusMessage = accept ? "Paired over encrypted local Wi-Fi" : "Pairing declined"
        #endif
    }

    public func broadcast(envelope: LocalSyncEnvelope) {
        #if canImport(MultipeerConnectivity) && os(iOS)
        guard let session, !session.connectedPeers.isEmpty else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(envelope) else { return }
        do {
            try session.send(data, toPeers: session.connectedPeers, with: .reliable)
            lastSyncDate = Date()
            statusMessage = "Synced locally · \(session.connectedPeers.count) device(s)"
        } catch {
            statusMessage = "Local sync retry needed: \(error.localizedDescription)"
        }
        #endif
    }
}

#if canImport(MultipeerConnectivity) && os(iOS)
extension LocalPeerSyncService: MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    nonisolated public func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let connectedNames = session.connectedPeers.map(\.displayName)
        let peerName = peerID.displayName
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.connectedPeerNames = connectedNames
            self.discoveredPeers = self.discoveredPeers.map { item in
                var copy = item
                copy.isConnected = connectedNames.contains(item.displayName)
                return copy
            }
            switch state {
            case .connected:
                self.statusMessage = "Connected locally to \(peerName)"
            case .connecting:
                self.statusMessage = "Establishing encrypted link with \(peerName)…"
            case .notConnected:
                self.statusMessage = connectedNames.isEmpty ? "Listening on local Wi-Fi · TLS Encrypted" : "Connected to \(connectedNames.count) device(s)"
            @unknown default:
                break
            }
        }
    }

    nonisolated public func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let envelope = try? decoder.decode(LocalSyncEnvelope.self, from: data) else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.lastSyncDate = Date()
            self.onReceiveEnvelope?(envelope)
        }
    }

    nonisolated public func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated public func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated public func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    nonisolated public func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        let code = context.flatMap { String(data: $0, encoding: .utf8) } ?? "000000"
        let peerName = peerID.displayName
        nonisolated(unsafe) let handler = invitationHandler
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.pendingPairingPeerName = peerName
            self.pairingCode = code
            self.pendingInvitationHandler = handler
        }
    }

    nonisolated public func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        let name = peerID.displayName
        nonisolated(unsafe) let capturedPeer = peerID
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.peerMap[name] = capturedPeer
            if !self.discoveredPeers.contains(where: { $0.id == name }) {
                self.discoveredPeers.append(DiscoveredPeer(id: name, displayName: name, isConnected: self.connectedPeerNames.contains(name)))
            }
        }
    }

    nonisolated public func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        let name = peerID.displayName
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.peerMap.removeValue(forKey: name)
            self.discoveredPeers.removeAll { $0.id == name }
        }
    }
}
#endif
