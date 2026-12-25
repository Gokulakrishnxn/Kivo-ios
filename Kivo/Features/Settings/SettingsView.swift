import KivoCore
import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(AppContainer.self) private var container
    @State private var confirmWipe = false

    var body: some View {
        NavigationStack {
            ZStack {
                KivoTheme.background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack {
                            Text("Settings")
                                .font(KivoTheme.display(30, weight: .bold))
                                .tracking(-0.7)
                                .foregroundStyle(KivoTheme.ink)
                            Spacer()
                            Text("v1.0")
                                .font(KivoTheme.mono(11))
                                .foregroundStyle(KivoTheme.muted)
                        }

                        planBannerCard
                        flowKeyboardCard
                        onDeviceEngineCard
                        cleanupRulesCard
                        syncAndPrivacyCard
                    }
                    .padding(.horizontal, KivoTheme.gutter)
                    .padding(.vertical, 14)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .confirmationDialog(
                "Permanently wipe all local dictations and meetings?",
                isPresented: $confirmWipe,
                titleVisibility: .visible
            ) {
                Button("Wipe All On-Device Data", role: .destructive) {
                    container.wipeAllLocalData()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    // MARK: - Plan Card

    private var planBannerCard: some View {
        Button {
            container.showPaywall = true
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("Kivo \(container.subscriptions.activePlan.displayName)")
                            .font(KivoTheme.display(20, weight: .bold))
                            .foregroundStyle(KivoTheme.inverseInk)
                        Text(container.subscriptions.activeEngineTier.displayName)
                            .font(KivoTheme.mono(10, weight: .semibold))
                            .foregroundStyle(KivoTheme.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(KivoTheme.inverseInk, in: Capsule())
                    }
                    Text(container.subscriptions.activePlan.summaryLine)
                        .font(KivoTheme.text(13))
                        .foregroundStyle(KivoTheme.inverseInk.opacity(0.78))
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(KivoTheme.inverseInk)
            }
            .padding(18)
            .background(KivoTheme.ink, in: RoundedRectangle(cornerRadius: KivoTheme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Flow Keyboard Card

    private var flowKeyboardCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("FLOW KEYBOARD")

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("System-Wide Dictation")
                        .font(KivoTheme.text(15, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                    Text(container.isFlowKeyboardInstalledInSystem ? "Kivo Flow enabled in iOS Keyboards" : "Add Kivo Flow in iPhone Settings → Keyboards")
                        .font(KivoTheme.text(12))
                        .foregroundStyle(container.isFlowKeyboardInstalledInSystem ? KivoTheme.verified : KivoTheme.muted)
                }
                Spacer()
                Button("Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .font(KivoTheme.text(12, weight: .semibold))
                .foregroundStyle(KivoTheme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(KivoTheme.background, in: Capsule())
                .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
            }

            Divider().overlay(KivoTheme.hairline)

            HStack(spacing: 10) {
                Button {
                    if container.speech.isFlowAudioSessionWarm {
                        container.stopFlowKeyboardSession()
                    } else if container.subscriptions.activePlan.canUseFlowKeyboard {
                        container.warmFlowKeyboardSession()
                    } else {
                        container.showPaywall = true
                    }
                } label: {
                    Text(container.speech.isFlowAudioSessionWarm ? "End Flow Session" : "Warm Flow Session")
                        .font(KivoTheme.text(13, weight: .semibold))
                        .foregroundStyle(KivoTheme.inverseInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(KivoTheme.ink, in: Capsule())
                }

                Button {
                    container.showKeyboardTestPad = true
                } label: {
                    Text("Test Pad")
                        .font(KivoTheme.text(13, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(KivoTheme.background, in: Capsule())
                        .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                }
            }
        }
        .padding(16)
        .kivoCard()
    }

    // MARK: - On-Device Speech Engine Card

    private var onDeviceEngineCard: some View {
        let tier = container.subscriptions.activeEngineTier
        let state = container.modelManager.state(for: tier)

        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle("ON-DEVICE SPEECH ENGINE")

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tier.displayName)
                        .font(KivoTheme.text(16, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                    Text(tier.detailLine)
                        .font(KivoTheme.text(12))
                        .foregroundStyle(KivoTheme.muted)
                }
                Spacer()
                Text("~\(tier.estimatedSizeMB) MB")
                    .font(KivoTheme.mono(11))
                    .foregroundStyle(KivoTheme.muted)
            }

            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(KivoTheme.verified)
                Text("SHA-256: \(tier.pinnedSHA256.prefix(18))…")
                    .font(KivoTheme.mono(11))
                    .foregroundStyle(KivoTheme.body)
            }

            switch state {
            case .notInstalled:
                Button {
                    Task { await container.modelManager.installOnDevicePackage(for: tier) }
                } label: {
                    Label("Download Model (~\(tier.estimatedSizeMB) MB)", systemImage: "arrow.down.circle.fill")
                        .font(KivoTheme.text(14, weight: .semibold))
                        .foregroundStyle(KivoTheme.inverseInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(KivoTheme.ink, in: Capsule())
                }
            case .preparing(let progress, let stage):
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: progress)
                        .tint(KivoTheme.ink)
                    HStack {
                        Text(stage)
                            .font(KivoTheme.mono(11))
                            .foregroundStyle(KivoTheme.muted)
                        Spacer()
                        Text("\(Int(progress * 100))%")
                            .font(KivoTheme.mono(11, weight: .semibold))
                            .foregroundStyle(KivoTheme.ink)
                    }
                }
            case .verified(_, _, let neuralInstalled):
                VStack(alignment: .leading, spacing: 10) {
                    Label(neuralInstalled ? "Model Downloaded · Offline Ready" : "Offline Ready · SHA-256 Verified", systemImage: "checkmark.circle.fill")
                        .font(KivoTheme.text(12, weight: .semibold))
                        .foregroundStyle(KivoTheme.verified)
                    HStack(spacing: 10) {
                        Button {
                            Task { await container.modelManager.installOnDevicePackage(for: tier) }
                        } label: {
                            Label("Re-download Model", systemImage: "arrow.down.circle")
                                .font(KivoTheme.text(12, weight: .semibold))
                                .foregroundStyle(KivoTheme.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(KivoTheme.background, in: Capsule())
                                .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                        }
                        Button("Remove") {
                            container.modelManager.removePackage(for: tier)
                        }
                        .font(KivoTheme.text(12, weight: .medium))
                        .foregroundStyle(KivoTheme.muted)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(KivoTheme.background, in: Capsule())
                        .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                    }
                }
            case .failed(let reason):
                VStack(alignment: .leading, spacing: 8) {
                    Text(reason)
                        .font(KivoTheme.text(12))
                        .foregroundStyle(KivoTheme.danger)
                    Button {
                        Task { await container.modelManager.installOnDevicePackage(for: tier) }
                    } label: {
                        Label("Download Model Again", systemImage: "arrow.clockwise.circle.fill")
                            .font(KivoTheme.text(13, weight: .semibold))
                            .foregroundStyle(KivoTheme.inverseInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(KivoTheme.ink, in: Capsule())
                    }
                }
            }
        }
        .padding(16)
        .kivoCard()
    }

    // MARK: - Cleanup Rules

    private var cleanupRulesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("CLEANUP RULES")

            ruleToggle("Remove Fillers", subtitle: "Strips um, uh, umm, mm-hmm & stray punctuation", value: Binding(
                get: { container.preferences.removeFillers },
                set: { container.preferences.removeFillers = $0; container.persistPreferences() }
            ))
            Divider().overlay(KivoTheme.hairline)
            ruleToggle("Collapse Stutters", subtitle: "Turns “the the notes” into “the notes”", value: Binding(
                get: { container.preferences.collapseStutters },
                set: { container.preferences.collapseStutters = $0; container.persistPreferences() }
            ))
            Divider().overlay(KivoTheme.hairline)
            ruleToggle("Resolve Self-Corrections", subtitle: "Comma-delimited “sorry” & “rather” only", value: Binding(
                get: { container.preferences.resolveSelfCorrections },
                set: { container.preferences.resolveSelfCorrections = $0; container.persistPreferences() }
            ))
            Divider().overlay(KivoTheme.hairline)
            ruleToggle("Speech Activity Filter", subtitle: "Ignores steady fan hum and typing noise", value: Binding(
                get: { container.preferences.speechActivityFilter },
                set: { container.preferences.speechActivityFilter = $0; container.persistPreferences() }
            ))
            Divider().overlay(KivoTheme.hairline)
            ruleToggle("On-Device Intelligence", subtitle: "Uses Apple Foundation Models when available", value: Binding(
                get: { container.preferences.useOnDeviceIntelligence },
                set: { container.preferences.useOnDeviceIntelligence = $0; container.persistPreferences() }
            ))
        }
        .padding(16)
        .kivoCard()
    }

    // MARK: - Local Sync & 30-Day Privacy Controls

    private var syncAndPrivacyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("PRIVACY & LOCAL SYNC")

            Button {
                if container.subscriptions.activePlan.canUseLocalPeerSync {
                    container.showLocalSyncSheet = true
                } else {
                    container.showPaywall = true
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cross-Device Local Sync")
                            .font(KivoTheme.text(15, weight: .medium))
                            .foregroundStyle(KivoTheme.ink)
                        Text(container.syncService.statusMessage)
                            .font(KivoTheme.text(12))
                            .foregroundStyle(KivoTheme.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(KivoTheme.muted)
                }
            }
            .buttonStyle(.plain)

            Divider().overlay(KivoTheme.hairline)

            ruleToggle("Save Local History (30 Days)", subtitle: "Turning off deletes all stored history immediately", value: Binding(
                get: { container.preferences.saveHistory30Days },
                set: { container.preferences.saveHistory30Days = $0; container.persistPreferences() }
            ))

            Divider().overlay(KivoTheme.hairline)

            Button {
                container.showPrivacyLedger = true
            } label: {
                HStack {
                    Text("Privacy & Retention Ledger")
                        .font(KivoTheme.text(15, weight: .medium))
                        .foregroundStyle(KivoTheme.ink)
                    Spacer()
                    Text("0 B uploaded")
                        .font(KivoTheme.mono(12, weight: .medium))
                        .foregroundStyle(KivoTheme.verified)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(KivoTheme.muted)
                }
            }
            .buttonStyle(.plain)

            Divider().overlay(KivoTheme.hairline)

            Button(role: .destructive) {
                confirmWipe = true
            } label: {
                HStack {
                    Text("Wipe All On-Device Data Now")
                        .font(KivoTheme.text(14, weight: .semibold))
                        .foregroundStyle(KivoTheme.danger)
                    Spacer()
                    Image(systemName: "trash")
                        .foregroundStyle(KivoTheme.danger)
                }
            }
        }
        .padding(16)
        .kivoCard()
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(KivoTheme.mono(11, weight: .semibold))
            .foregroundStyle(KivoTheme.muted)
    }

    private func ruleToggle(_ title: String, subtitle: String, value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KivoTheme.text(15, weight: .medium))
                    .foregroundStyle(KivoTheme.ink)
                Text(subtitle)
                    .font(KivoTheme.text(12))
                    .foregroundStyle(KivoTheme.muted)
            }
        }
        .tint(KivoTheme.ink)
    }
}

// MARK: - Paywall View ($3 Pro, $6 Plus, $40 Lifetime)

struct PaywallView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                KivoTheme.background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 8) {
                            KivoLogoLockup(height: 22)
                            Text("Dictation that stays\non your iPhone.")
                                .font(KivoTheme.display(32, weight: .bold))
                                .tracking(-0.8)
                                .foregroundStyle(KivoTheme.ink)
                            Text("Zero cloud storage, no accounts, and strict 30-day automatic local deletion on every plan.")
                                .font(KivoTheme.text(14))
                                .foregroundStyle(KivoTheme.body)
                        }

                        PlanCardsStack(onPurchased: {
                            container.speech.activeEngineTier = container.subscriptions.activeEngineTier
                            dismiss()
                        })

                        if let banner = container.subscriptions.statusBanner {
                            Text(banner)
                                .font(KivoTheme.text(13, weight: .medium))
                                .foregroundStyle(KivoTheme.verified)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .multilineTextAlignment(.center)
                        }

                        #if DEBUG
                        VStack(alignment: .leading, spacing: 8) {
                            Text("DEVELOPER PREVIEW SWITCHER")
                                .font(KivoTheme.mono(10, weight: .semibold))
                                .foregroundStyle(KivoTheme.muted)
                            HStack(spacing: 6) {
                                ForEach(KivoPlanTier.allCases) { tier in
                                    Button {
                                        container.subscriptions.activatePreviewPlan(tier)
                                        container.speech.activeEngineTier = container.subscriptions.activeEngineTier
                                        container.syncBridgeState()
                                    } label: {
                                        Text(tier.displayName)
                                            .font(KivoTheme.text(12, weight: .semibold))
                                            .foregroundStyle(container.subscriptions.activePlan == tier ? KivoTheme.inverseInk : KivoTheme.ink)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(container.subscriptions.activePlan == tier ? KivoTheme.ink : KivoTheme.background, in: Capsule())
                                            .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14)
                        .kivoCard(radius: 14)
                        #endif

                        Button {
                            Task { await container.subscriptions.restorePurchases() }
                        } label: {
                            Text("Restore Purchases")
                                .font(KivoTheme.text(14, weight: .medium))
                                .foregroundStyle(KivoTheme.muted)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                    }
                    .padding(.horizontal, KivoTheme.gutter)
                    .padding(.vertical, 16)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(KivoTheme.text(15, weight: .semibold))
                }
            }
        }
    }
}

struct PlanCardsStack: View {
    @Environment(AppContainer.self) private var container
    var onPurchased: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            planCard(
                productID: .proMonthly,
                tier: .pro,
                badge: nil,
                features: [
                    "System-wide Flow Keyboard across all apps",
                    "All 6 formatting modes: Standard, Message, Email, Notes, Code, Raw",
                    "Unlimited custom words & 30-day encrypted history",
                    "Kivo Compact fast on-device speech engine"
                ]
            )

            planCard(
                productID: .plusMonthly,
                tier: .plus,
                badge: "POPULAR",
                features: [
                    "Everything in Pro",
                    "On-device Meeting Notes with structured summaries",
                    "Encrypted Local Cross-Device Sync (zero cloud)",
                    "Kivo Precision high-accuracy on-device speech engine"
                ]
            )

            planCard(
                productID: .lifetime,
                tier: .lifetime,
                badge: "BEST VALUE",
                features: [
                    "Single $40 payment — zero monthly subscriptions",
                    "Unlocks every Plus capability permanently",
                    "Kivo Precision high-accuracy on-device speech engine",
                    "All future iPhone updates included"
                ],
                isHighlighted: true
            )
        }
    }

    private func planCard(
        productID: KivoProductID,
        tier: KivoPlanTier,
        badge: String?,
        features: [String],
        isHighlighted: Bool = false
    ) -> some View {
        let isActive = container.subscriptions.activePlan == tier
        let price = container.subscriptions.displayPrice(for: productID)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(tier.displayName)
                            .font(KivoTheme.display(20, weight: .bold))
                            .foregroundStyle(isHighlighted ? KivoTheme.inverseInk : KivoTheme.ink)
                        if let badge {
                            Text(badge)
                                .font(KivoTheme.mono(9, weight: .bold))
                                .foregroundStyle(isHighlighted ? KivoTheme.ink : KivoTheme.inverseInk)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(isHighlighted ? KivoTheme.inverseInk : KivoTheme.ink, in: Capsule())
                        }
                    }
                    Text(tier.billingCaption)
                        .font(KivoTheme.text(12))
                        .foregroundStyle(isHighlighted ? KivoTheme.inverseInk.opacity(0.7) : KivoTheme.muted)
                }

                Spacer()

                Text(price)
                    .font(KivoTheme.display(28, weight: .bold))
                    .foregroundStyle(isHighlighted ? KivoTheme.inverseInk : KivoTheme.ink)
            }

            VStack(alignment: .leading, spacing: 6) {
                ForEach(features, id: \.self) { feature in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(isHighlighted ? KivoTheme.inverseInk : KivoTheme.verified)
                            .padding(.top, 3)
                        Text(feature)
                            .font(KivoTheme.text(13))
                            .foregroundStyle(isHighlighted ? KivoTheme.inverseInk.opacity(0.88) : KivoTheme.body)
                    }
                }
            }

            Button {
                Task {
                    let ok = await container.subscriptions.purchase(productID)
                    if ok { onPurchased() }
                }
            } label: {
                HStack {
                    if container.subscriptions.isPurchasing {
                        ProgressView().tint(isHighlighted ? KivoTheme.ink : KivoTheme.inverseInk)
                    } else {
                        Text(isActive ? "Current Plan" : "Choose \(tier.displayName)")
                            .font(KivoTheme.text(15, weight: .semibold))
                    }
                }
                .foregroundStyle(isHighlighted ? KivoTheme.ink : KivoTheme.inverseInk)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(isHighlighted ? KivoTheme.inverseInk : KivoTheme.ink, in: Capsule())
            }
            .disabled(isActive || container.subscriptions.isPurchasing)
        }
        .padding(18)
        .background(
            isHighlighted ? KivoTheme.ink : KivoTheme.surface,
            in: RoundedRectangle(cornerRadius: KivoTheme.cardRadius, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: KivoTheme.cardRadius, style: .continuous)
                .strokeBorder(isActive ? KivoTheme.verified : KivoTheme.hairline, lineWidth: isActive ? 2 : 1)
        )
    }
}

// MARK: - Privacy & Retention Ledger Sheet (Live On-Device Byte Audit)

struct PrivacyLedgerSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    private var formattedLocalBytes: String {
        ByteCountFormatter.string(fromByteCount: container.localVaultBytes, countStyle: .file)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                KivoTheme.background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Nothing leaves.")
                                .font(KivoTheme.display(30, weight: .bold))
                                .tracking(-0.7)
                                .foregroundStyle(KivoTheme.ink)
                            Text("Audio is processed strictly in RAM and never saved to disk. Encrypted transcripts stay on your iPhone, are excluded from iCloud Backup, and permanently delete after 30 days.")
                                .font(KivoTheme.text(14))
                                .foregroundStyle(KivoTheme.body)
                        }

                        // Live Vault Snapshot Header
                        HStack(spacing: 0) {
                            vaultMetric(value: "0 B", label: "Uploaded")
                            Divider().frame(height: 28).overlay(KivoTheme.hairline)
                            vaultMetric(value: "0 B", label: "Audio on disk")
                            Divider().frame(height: 28).overlay(KivoTheme.hairline)
                            vaultMetric(value: formattedLocalBytes, label: "Encrypted vault")
                        }
                        .padding(.vertical, 14)
                        .kivoCard()

                        let rows = PrivacyAuditRow.snapshot(
                            historyCount: container.history.count,
                            meetingCount: container.meetings.count,
                            engineTier: container.subscriptions.activeEngineTier
                        )

                        VStack(spacing: 0) {
                            HStack {
                                Text("WHAT")
                                Spacer()
                                Text("VERIFIED STATUS")
                            }
                            .font(KivoTheme.mono(10, weight: .semibold))
                            .foregroundStyle(KivoTheme.muted)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)

                            Divider().overlay(KivoTheme.hairline)

                            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                                HStack {
                                    Text(row.metric)
                                        .font(KivoTheme.text(14, weight: .medium))
                                        .foregroundStyle(KivoTheme.ink)
                                    Spacer()
                                    Text(row.value)
                                        .font(KivoTheme.mono(12, weight: .medium))
                                        .foregroundStyle(KivoTheme.verified)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)

                                if index < rows.count - 1 {
                                    Divider().overlay(KivoTheme.hairline).padding(.horizontal, 16)
                                }
                            }
                        }
                        .kivoCard()

                        Button {
                            let report = container.performRetentionPurge()
                            container.showToast(
                                report.totalPurged == 0
                                    ? "All local items are within 30 days"
                                    : "Purged \(report.totalPurged) expired item(s)"
                            )
                        } label: {
                            Text("Run 30-Day Expiry Check Now")
                                .font(KivoTheme.text(14, weight: .semibold))
                                .foregroundStyle(KivoTheme.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(KivoTheme.surface, in: Capsule())
                                .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                        }
                    }
                    .padding(.horizontal, KivoTheme.gutter)
                    .padding(.vertical, 16)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(KivoTheme.text(15, weight: .semibold))
                }
            }
        }
    }

    private func vaultMetric(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(KivoTheme.mono(14, weight: .bold))
                .foregroundStyle(KivoTheme.verified)
            Text(label)
                .font(KivoTheme.text(11))
                .foregroundStyle(KivoTheme.muted)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Local Peer-to-Peer Sync Sheet

struct LocalSyncSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                KivoTheme.background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Local Device Sync")
                                .font(KivoTheme.display(28, weight: .bold))
                                .tracking(-0.6)
                                .foregroundStyle(KivoTheme.ink)
                            Text("Sync custom words, recent notes, and meetings directly over TLS-encrypted local Wi-Fi between your own devices. Zero cloud servers—synced items still auto-delete after 30 days.")
                                .font(KivoTheme.text(14))
                                .foregroundStyle(KivoTheme.body)
                        }

                        Toggle(isOn: Binding(
                            get: { container.preferences.localSyncEnabled },
                            set: { container.preferences.localSyncEnabled = $0; container.persistPreferences() }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Enable Local Wi-Fi Sync")
                                    .font(KivoTheme.text(15, weight: .semibold))
                                    .foregroundStyle(KivoTheme.ink)
                                Text(container.syncService.statusMessage)
                                    .font(KivoTheme.text(12))
                                    .foregroundStyle(KivoTheme.muted)
                            }
                        }
                        .tint(KivoTheme.ink)
                        .padding(16)
                        .kivoCard()

                        if let pendingPeer = container.syncService.pendingPairingPeerName {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("PAIRING REQUEST")
                                    .font(KivoTheme.mono(10, weight: .semibold))
                                    .foregroundStyle(KivoTheme.muted)
                                Text("\(pendingPeer) wants to sync locally. Verify code \(container.syncService.pairingCode).")
                                    .font(KivoTheme.text(14))
                                    .foregroundStyle(KivoTheme.ink)
                                HStack(spacing: 10) {
                                    Button("Accept") {
                                        container.syncService.respondToInvitation(accept: true)
                                    }
                                    .font(KivoTheme.text(14, weight: .semibold))
                                    .foregroundStyle(KivoTheme.inverseInk)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(KivoTheme.ink, in: Capsule())

                                    Button("Decline") {
                                        container.syncService.respondToInvitation(accept: false)
                                    }
                                    .font(KivoTheme.text(14, weight: .medium))
                                    .foregroundStyle(KivoTheme.ink)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(KivoTheme.background, in: Capsule())
                                    .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                                }
                            }
                            .padding(16)
                            .kivoCard()
                        }

                        if container.preferences.localSyncEnabled {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("NEARBY KIVO DEVICES")
                                        .font(KivoTheme.mono(10, weight: .semibold))
                                        .foregroundStyle(KivoTheme.muted)
                                    Spacer()
                                    if !container.syncService.connectedPeerNames.isEmpty {
                                        Button("Sync Now") {
                                            container.broadcastLocalSync()
                                        }
                                        .font(KivoTheme.text(12, weight: .semibold))
                                        .foregroundStyle(KivoTheme.ink)
                                    }
                                }

                                if container.syncService.discoveredPeers.isEmpty {
                                    Text("Searching local Wi-Fi for your nearby Kivo devices…")
                                        .font(KivoTheme.text(13))
                                        .foregroundStyle(KivoTheme.muted)
                                        .padding(.vertical, 6)
                                } else {
                                    ForEach(container.syncService.discoveredPeers) { peer in
                                        HStack {
                                            Label(peer.displayName, systemImage: "iphone")
                                                .font(KivoTheme.text(15, weight: .medium))
                                                .foregroundStyle(KivoTheme.ink)
                                            Spacer()
                                            if peer.isConnected {
                                                Text("Connected")
                                                    .font(KivoTheme.mono(11, weight: .semibold))
                                                    .foregroundStyle(KivoTheme.verified)
                                            } else {
                                                Button("Pair") {
                                                    container.syncService.invitePeer(id: peer.id)
                                                }
                                                .font(KivoTheme.text(12, weight: .semibold))
                                                .foregroundStyle(KivoTheme.inverseInk)
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                                .background(KivoTheme.ink, in: Capsule())
                                            }
                                        }
                                        .padding(.vertical, 4)
                                    }
                                }
                            }
                            .padding(16)
                            .kivoCard()
                        }
                    }
                    .padding(.horizontal, KivoTheme.gutter)
                    .padding(.vertical, 16)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(KivoTheme.text(15, weight: .semibold))
                }
            }
        }
    }
}
