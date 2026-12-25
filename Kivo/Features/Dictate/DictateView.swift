import KivoCore
import SwiftUI

struct DictateView: View {
    @Environment(AppContainer.self) private var container
    @Namespace private var modePillNamespace
    @State private var showRawComparison = false
    @State private var isPressingOrb = false
    @State private var holdActivated = false
    @State private var holdWorkItem: DispatchWorkItem?

    private var isListening: Bool { container.speech.status == .listening }
    private var isProcessing: Bool { container.speech.status == .processing }

    private var activeTranscriptText: String {
        isListening ? container.speech.liveCleanedTranscript : container.currentCleanedText
    }

    private var activeRawText: String {
        isListening ? container.speech.liveRawTranscript : container.currentRawText
    }

    private var activeStats: CleanupResult? {
        isListening ? container.speech.lastCleanupStats : container.currentCleanupStats
    }

    private var wordCount: Int {
        activeTranscriptText.split(whereSeparator: \.isWhitespace).count
    }

    var body: some View {
        NavigationStack {
            ZStack {
                KivoTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    headerBar
                        .padding(.horizontal, KivoTheme.gutter)
                        .padding(.top, 8)
                        .padding(.bottom, 12)

                    modePillStrip
                        .padding(.bottom, 12)

                    modelInstallBannerIfNeeded
                        .padding(.horizontal, KivoTheme.gutter)

                    transcriptStageCard
                        .padding(.horizontal, KivoTheme.gutter)

                    Spacer(minLength: 14)

                    captureStudioDock
                        .padding(.horizontal, KivoTheme.gutter)
                        .padding(.bottom, 12)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: - Top Header

    private var headerBar: some View {
        HStack(spacing: 10) {
            KivoLogoLockup(height: 21)

            Spacer()

            Button {
                container.showPrivacyLedger = true
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(KivoTheme.verified)
                        .frame(width: 7, height: 7)
                    Text("On-Device · 0 B")
                        .font(KivoTheme.mono(11, weight: .medium))
                        .foregroundStyle(KivoTheme.ink)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(KivoTheme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
            }

            Button {
                container.showPaywall = true
            } label: {
                Text(container.subscriptions.activePlan.displayName)
                    .font(KivoTheme.text(12, weight: .semibold))
                    .foregroundStyle(container.subscriptions.activePlan == .free ? KivoTheme.ink : KivoTheme.inverseInk)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(
                        container.subscriptions.activePlan == .free ? KivoTheme.surface : KivoTheme.ink,
                        in: Capsule()
                    )
                    .overlay(
                        Capsule().strokeBorder(KivoTheme.hairline, lineWidth: container.subscriptions.activePlan == .free ? 1 : 0)
                    )
            }
        }
    }

    // MARK: - 6-Mode Segmented Pill Strip

    private var modePillStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(DictationMode.allCases) { mode in
                    let isSelected = container.selectedMode == mode
                    let isLocked = mode.requiresProOrHigher && !container.subscriptions.activePlan.canUseAllFormattingModes
                    Button {
                        withAnimation(KivoTheme.smoothCurve) {
                            container.selectMode(mode)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(mode.title)
                                .font(KivoTheme.text(13, weight: isSelected ? .semibold : .medium))
                            if isLocked {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 9))
                            }
                        }
                        .foregroundStyle(isSelected ? KivoTheme.ink : KivoTheme.muted)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(KivoTheme.elevated)
                                    .shadow(color: .black.opacity(0.07), radius: 4, y: 1)
                                    .matchedGeometryEffect(id: "mode-pill", in: modePillNamespace)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(KivoTheme.pillTrack, in: Capsule())
            .padding(.horizontal, KivoTheme.gutter)
        }
    }

    // MARK: - Live On-Device Model Installation Status Pill

    @ViewBuilder
    private var modelInstallBannerIfNeeded: some View {
        let tier = container.subscriptions.activeEngineTier
        let state = container.modelManager.state(for: tier)
        switch state {
        case .notInstalled:
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(tier.displayName) not downloaded")
                        .font(KivoTheme.text(12, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                    Text("On-device speech model (~\(tier.estimatedSizeMB) MB)")
                        .font(KivoTheme.mono(10))
                        .foregroundStyle(KivoTheme.muted)
                }
                Spacer()
                Button {
                    Task { await container.modelManager.installOnDevicePackage(for: tier) }
                } label: {
                    Label("Download Model", systemImage: "arrow.down.circle.fill")
                        .font(KivoTheme.text(12, weight: .semibold))
                        .foregroundStyle(KivoTheme.inverseInk)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(KivoTheme.ink, in: Capsule())
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .kivoCard(radius: 14)
            .padding(.bottom, 10)
        case .preparing(let progress, let stage):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(KivoTheme.ink)
                    Text(stage)
                        .font(KivoTheme.mono(11, weight: .medium))
                        .foregroundStyle(KivoTheme.ink)
                        .lineLimit(1)
                    Spacer()
                    Text("\(Int(progress * 100))%")
                        .font(KivoTheme.mono(11, weight: .semibold))
                        .foregroundStyle(KivoTheme.muted)
                }
                ProgressView(value: progress)
                    .tint(KivoTheme.ink)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .kivoCard(radius: 14)
            .padding(.bottom, 10)
        case .failed(let reason):
            HStack(spacing: 8) {
                Image(systemName: "arrow.clockwise.circle")
                    .foregroundStyle(KivoTheme.ink)
                Text(reason)
                    .font(KivoTheme.text(12))
                    .foregroundStyle(KivoTheme.body)
                    .lineLimit(2)
                Spacer()
                Button("Retry") {
                    Task { await container.modelManager.installOnDevicePackage(for: tier) }
                }
                .font(KivoTheme.text(12, weight: .semibold))
                .foregroundStyle(KivoTheme.ink)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .kivoCard(radius: 14)
            .padding(.bottom, 10)
        default:
            EmptyView()
        }
    }

    // MARK: - Ambient Frosted Transcript Stage

    private var transcriptStageCard: some View {
        ZStack {
            KivoAmbientBackdrop(intensity: isListening ? 0.34 : 0.16)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(isListening ? KivoTheme.ink.opacity(0.35) : KivoTheme.hairline, lineWidth: isListening ? 1.5 : 1)
                )
                .animation(KivoTheme.smoothCurve, value: isListening)

            VStack(alignment: .leading, spacing: 12) {
                // Stage Chrome Header
                HStack(spacing: 8) {
                    Label(container.selectedMode.title, systemImage: container.selectedMode.sfSymbol)
                        .font(KivoTheme.text(12, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(KivoTheme.surface, in: Capsule())

                    if wordCount > 0 {
                        Text("\(wordCount) \(wordCount == 1 ? "word" : "words")")
                            .font(KivoTheme.mono(11))
                            .foregroundStyle(KivoTheme.muted)
                    }

                    Spacer()

                    if !activeRawText.isEmpty && container.selectedMode != .raw {
                        Button {
                            withAnimation(KivoTheme.quickCurve) {
                                showRawComparison.toggle()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: showRawComparison ? "eye.slash" : "text.magnifyingglass")
                                    .font(.system(size: 11))
                                Text(showRawComparison ? "Hide raw" : "You said")
                                    .font(KivoTheme.text(12, weight: .medium))
                            }
                            .foregroundStyle(KivoTheme.body)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(KivoTheme.surface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Cleanup Telemetry Pills (when Kivo actively stripped fillers/stutters/vocab)
                if let stats = activeStats,
                   container.selectedMode != .raw,
                   (stats.fillersRemoved > 0 || stats.stuttersCollapsed > 0 || stats.vocabularyReplacements > 0) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            if stats.fillersRemoved > 0 {
                                cleanupBadge("\(stats.fillersRemoved) filler\(stats.fillersRemoved == 1 ? "" : "s") removed")
                            }
                            if stats.stuttersCollapsed > 0 {
                                cleanupBadge("\(stats.stuttersCollapsed) stutter\(stats.stuttersCollapsed == 1 ? "" : "s") fixed")
                            }
                            if stats.vocabularyReplacements > 0 {
                                cleanupBadge("\(stats.vocabularyReplacements) custom word\(stats.vocabularyReplacements == 1 ? "" : "s")")
                            }
                        }
                    }
                    .transition(.opacity)
                }

                // Expandable Raw Transcript Diff Box
                if showRawComparison && !activeRawText.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("RAW SPEECH")
                            .font(KivoTheme.mono(9, weight: .bold))
                            .foregroundStyle(KivoTheme.muted)
                        Text("“\(activeRawText)”")
                            .font(KivoTheme.text(13))
                            .foregroundStyle(KivoTheme.muted)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(KivoTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                // Mode-Contextual Main Output Canvas
                ScrollView(showsIndicators: false) {
                    if activeTranscriptText.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 4) {
                                Text(isListening ? "Listening on your iPhone…" : "Your words go here.")
                                    .font(container.selectedMode == .code ? KivoTheme.mono(20) : KivoTheme.display(26, weight: .medium))
                                    .tracking(container.selectedMode == .code ? 0 : -0.5)
                                    .foregroundStyle(KivoTheme.muted.opacity(0.62))
                                BlinkingCaretView(height: 24)
                            }
                            Text(container.selectedMode.subtitle)
                                .font(KivoTheme.text(14))
                                .foregroundStyle(KivoTheme.muted)

                            if container.totalWordsDictated30d > 0 {
                                HStack(spacing: 12) {
                                    Label("\(container.totalWordsDictated30d) words (30d)", systemImage: "text.word.spacing")
                                    if container.estimatedMinutesSaved30d > 0 {
                                        Label("~\(container.estimatedMinutesSaved30d)m saved", systemImage: "bolt")
                                    }
                                }
                                .font(KivoTheme.mono(11))
                                .foregroundStyle(KivoTheme.muted.opacity(0.8))
                                .padding(.top, 10)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 10)
                    } else {
                        formattedModeOutput(activeTranscriptText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 195, maxHeight: .infinity)

                if case .error(let message) = container.speech.status {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                        Text(message)
                            .font(KivoTheme.text(12, weight: .medium))
                    }
                    .foregroundStyle(KivoTheme.danger)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(KivoTheme.dangerSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                Divider().overlay(KivoTheme.hairline)

                // Canvas Action Bar
                HStack(spacing: 8) {
                    actionChip(title: "Copy", icon: "doc.on.doc", emphasized: !activeTranscriptText.isEmpty, disabled: activeTranscriptText.isEmpty) {
                        container.copyCurrentText()
                    }

                    if container.previousCleanedText != nil {
                        actionChip(title: "Undo", icon: "arrow.uturn.backward", emphasized: false, disabled: false) {
                            container.undoLastOutput()
                        }
                    }

                    if !activeTranscriptText.isEmpty {
                        ShareLink(item: activeTranscriptText) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .font(KivoTheme.text(13, weight: .medium))
                                .foregroundStyle(KivoTheme.ink)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(KivoTheme.surface, in: Capsule())
                                .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                        }
                    }

                    Spacer()

                    if !activeTranscriptText.isEmpty && container.speech.status == .idle {
                        Button {
                            withAnimation(KivoTheme.quickCurve) {
                                container.clearCanvas()
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(KivoTheme.muted)
                                .frame(width: 34, height: 34)
                                .background(KivoTheme.surface, in: Circle())
                                .overlay(Circle().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                        }
                        .accessibilityLabel("Clear transcript")
                    }
                }
            }
            .padding(18)
            .background(KivoTheme.elevated.opacity(0.95), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 1))
            .padding(8)
        }
    }

    @ViewBuilder
    private func formattedModeOutput(_ text: String) -> some View {
        switch container.selectedMode {
        case .code:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Circle().fill(KivoTheme.hairline).frame(width: 7, height: 7)
                    Circle().fill(KivoTheme.hairline).frame(width: 7, height: 7)
                    Circle().fill(KivoTheme.hairline).frame(width: 7, height: 7)
                    Spacer()
                    Text("CODE")
                        .font(KivoTheme.mono(9, weight: .semibold))
                        .foregroundStyle(KivoTheme.muted)
                }
                Text(text)
                    .font(KivoTheme.mono(17, weight: .medium))
                    .foregroundStyle(KivoTheme.ink)
                    .lineSpacing(5)
                    .textSelection(.enabled)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(KivoTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        case .message:
            Text(text)
                .font(KivoTheme.text(20, weight: .medium))
                .foregroundStyle(KivoTheme.inverseInk)
                .lineSpacing(4)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(KivoTheme.ink, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .textSelection(.enabled)
        default:
            Text(text)
                .font(KivoTheme.display(23, weight: .medium))
                .tracking(-0.3)
                .lineSpacing(6)
                .foregroundStyle(KivoTheme.ink)
                .textSelection(.enabled)
        }
    }

    // MARK: - Sculpted Voice Capture Studio Dock

    private var captureStudioDock: some View {
        VStack(spacing: 12) {
            if container.speech.isFlowAudioSessionWarm {
                HStack(spacing: 8) {
                    Circle().fill(KivoTheme.verified).frame(width: 7, height: 7)
                    Text("Flow Keyboard session warm · Mic closed")
                        .font(KivoTheme.text(12, weight: .medium))
                        .foregroundStyle(KivoTheme.ink)
                    Spacer()
                    Button("Test") {
                        container.showKeyboardTestPad = true
                    }
                    .font(KivoTheme.text(12, weight: .semibold))
                    .foregroundStyle(KivoTheme.ink)
                    Button("End") {
                        container.stopFlowKeyboardSession()
                    }
                    .font(KivoTheme.text(12, weight: .semibold))
                    .foregroundStyle(KivoTheme.muted)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .kivoCard(radius: 14)
            }

            HStack(spacing: 18) {
                // Left secondary control: Discard (when listening) or Flow Keyboard Warmup/Test
                if isListening {
                    Button {
                        container.cancelDictation()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(KivoTheme.ink)
                            .frame(width: 50, height: 50)
                            .background(KivoTheme.surface, in: Circle())
                            .overlay(Circle().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                    }
                    .accessibilityLabel("Discard recording")
                } else {
                    Button {
                        if container.subscriptions.activePlan.canUseFlowKeyboard {
                            if container.speech.isFlowAudioSessionWarm {
                                container.showKeyboardTestPad = true
                            } else {
                                container.warmFlowKeyboardSession()
                            }
                        } else {
                            container.showPaywall = true
                        }
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: "keyboard")
                                .font(.system(size: 16, weight: .medium))
                            Text("Flow")
                                .font(KivoTheme.mono(8, weight: .semibold))
                        }
                        .foregroundStyle(container.speech.isFlowAudioSessionWarm ? KivoTheme.verified : KivoTheme.ink)
                        .frame(width: 50, height: 50)
                        .background(container.speech.isFlowAudioSessionWarm ? KivoTheme.verifiedSoft : KivoTheme.surface, in: Circle())
                        .overlay(Circle().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                    }
                    .accessibilityLabel("Flow Keyboard session")
                }

                // Center Sculpted Monochrome Voice Orb (Clean Tap-to-Toggle + Hold-to-Speak)
                ZStack {
                    if isListening {
                        Capsule()
                            .stroke(KivoTheme.ink.opacity(0.18), lineWidth: 2)
                            .frame(height: 66)
                            .scaleEffect(1.0 + CGFloat(container.speech.currentAudioLevel) * 0.14)
                            .animation(.easeOut(duration: 0.12), value: container.speech.currentAudioLevel)
                    }

                    HStack(spacing: 12) {
                        if isListening {
                            LiveWaveformView(
                                levels: container.speech.waveformLevels,
                                isActive: true,
                                barColor: KivoTheme.inverseInk,
                                maxHeight: 26,
                                barWidth: 3.2
                            )
                            Text(formattedDuration(container.speech.elapsedSeconds))
                                .font(KivoTheme.mono(14, weight: .semibold))
                                .foregroundStyle(KivoTheme.inverseInk)
                                .monospacedDigit()
                        } else if isProcessing {
                            ProgressView()
                                .tint(KivoTheme.inverseInk)
                            Text("Cleaning…")
                                .font(KivoTheme.text(15, weight: .semibold))
                                .foregroundStyle(KivoTheme.inverseInk)
                        } else {
                            KivoWaveMarkShape()
                                .fill(KivoTheme.inverseInk)
                                .frame(width: 26, height: 21)
                            Text("Tap or Hold to Speak")
                                .font(KivoTheme.text(15, weight: .semibold))
                                .foregroundStyle(KivoTheme.inverseInk)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 62)
                    .background(KivoTheme.ink, in: Capsule())
                    .shadow(color: .black.opacity(isListening ? 0.24 : 0.12), radius: isListening ? 18 : 10, y: 6)
                    .scaleEffect(isPressingOrb ? 0.96 : 1.0)
                    .animation(KivoTheme.springSnappy, value: isPressingOrb)
                }
                .contentShape(Capsule())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            guard !isPressingOrb else { return }
                            isPressingOrb = true
                            holdActivated = false

                            let work = DispatchWorkItem {
                                guard isPressingOrb, container.speech.status == .idle else { return }
                                holdActivated = true
                                Task { await container.startInAppDictation() }
                            }
                            holdWorkItem = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.34, execute: work)
                        }
                        .onEnded { _ in
                            holdWorkItem?.cancel()
                            holdWorkItem = nil
                            isPressingOrb = false

                            if holdActivated {
                                holdActivated = false
                                Task { await container.stopInAppDictation() }
                            } else {
                                container.toggleInAppDictation()
                            }
                        }
                )

                // Right Engine Tier Badge (tappable to open Settings / Engine)
                Button {
                    container.selectedTab = .settings
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: container.subscriptions.activeEngineTier == .precision ? "sparkles" : "bolt.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text(container.subscriptions.activeEngineTier == .precision ? "Prec" : "Fast")
                            .font(KivoTheme.mono(8, weight: .semibold))
                    }
                    .foregroundStyle(KivoTheme.ink)
                    .frame(width: 50, height: 50)
                    .background(KivoTheme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                }
                .accessibilityLabel("On-device engine settings")
            }

            Text(isListening ? "Release or tap again to insert cleaned text" : "Stays on your iPhone · Auto-deletes after 30 days")
                .font(KivoTheme.text(11))
                .foregroundStyle(KivoTheme.muted)
        }
    }

    private func cleanupBadge(_ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .bold))
            Text(text)
                .font(KivoTheme.mono(10, weight: .medium))
        }
        .foregroundStyle(KivoTheme.verified)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(KivoTheme.verifiedSoft, in: Capsule())
    }

    private func actionChip(title: String, icon: String, emphasized: Bool, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(KivoTheme.text(13, weight: .semibold))
                .foregroundStyle(
                    disabled ? KivoTheme.muted.opacity(0.45) : (emphasized ? KivoTheme.inverseInk : KivoTheme.ink)
                )
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    disabled ? KivoTheme.surface : (emphasized ? KivoTheme.ink : KivoTheme.surface),
                    in: Capsule()
                )
                .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: emphasized && !disabled ? 0 : 1))
        }
        .disabled(disabled)
    }

    private func formattedDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

/// Interactive in-app test pad so users can switch to Kivo Flow Keyboard and test live insertion immediately.
struct FlowKeyboardTestPadSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var scratchText: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                KivoTheme.background.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(container.speech.isFlowAudioSessionWarm ? KivoTheme.verified : KivoTheme.muted)
                            .frame(width: 8, height: 8)
                        Text(container.speech.isFlowAudioSessionWarm ? "Flow Session Warm — tap 🌐 to switch to Kivo Flow Keyboard" : "Warm Flow Session first, then tap below")
                            .font(KivoTheme.text(12, weight: .medium))
                            .foregroundStyle(KivoTheme.body)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kivoCard(radius: 12)

                    TextEditor(text: $scratchText)
                        .font(KivoTheme.text(17))
                        .focused($isFocused)
                        .scrollContentBackground(.hidden)
                        .padding(14)
                        .frame(maxHeight: .infinity)
                        .kivoCard(elevated: true)
                        .overlay(alignment: .topLeading) {
                            if scratchText.isEmpty {
                                Text("Tap here and switch to Kivo Flow Keyboard via the globe 🌐 button to test system-wide voice dictation…")
                                    .font(KivoTheme.text(15))
                                    .foregroundStyle(KivoTheme.muted.opacity(0.7))
                                    .padding(20)
                                    .allowsHitTesting(false)
                            }
                        }
                }
                .padding(.horizontal, KivoTheme.gutter)
                .padding(.vertical, 12)
            }
            .navigationTitle("Flow Keyboard Test Pad")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !scratchText.isEmpty {
                        Button("Clear") { scratchText = "" }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(KivoTheme.text(15, weight: .semibold))
                }
            }
            .onAppear {
                if !container.speech.isFlowAudioSessionWarm && container.subscriptions.activePlan.canUseFlowKeyboard {
                    container.warmFlowKeyboardSession()
                }
                isFocused = true
            }
        }
    }
}
