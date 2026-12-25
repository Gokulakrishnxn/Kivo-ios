import KivoCore
import SwiftUI

struct DictateView: View {
    @Environment(AppContainer.self) private var container
    @Namespace private var modePillNamespace
    @State private var showRawComparison = false
    @State private var isHoldingToSpeak = false

    private var activeTranscriptText: String {
        if container.speech.status == .listening {
            return container.speech.liveCleanedTranscript
        }
        return container.currentCleanedText
    }

    private var activeRawText: String {
        if container.speech.status == .listening {
            return container.speech.liveRawTranscript
        }
        return container.currentRawText
    }

    var body: some View {
        NavigationStack {
            ZStack {
                KivoTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    headerBar
                        .padding(.horizontal, KivoTheme.gutter)
                        .padding(.top, 10)
                        .padding(.bottom, 14)

                    modePillStrip
                        .padding(.bottom, 16)

                    transcriptCanvas
                        .padding(.horizontal, KivoTheme.gutter)

                    Spacer(minLength: 14)

                    captureDock
                        .padding(.horizontal, KivoTheme.gutter)
                        .padding(.bottom, 14)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 10) {
            KivoLogoLockup(height: 20)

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

    // MARK: - 6-Mode Sliding Pill Bar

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
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(KivoTheme.elevated)
                                    .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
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

    // MARK: - Main Transcript Canvas

    private var transcriptCanvas: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(container.selectedMode.title, systemImage: container.selectedMode.sfSymbol)
                    .font(KivoTheme.text(12, weight: .semibold))
                    .foregroundStyle(KivoTheme.muted)

                Spacer()

                if !activeRawText.isEmpty && container.selectedMode != .raw {
                    Button {
                        withAnimation(KivoTheme.quickCurve) {
                            showRawComparison.toggle()
                        }
                    } label: {
                        Text(showRawComparison ? "Hide raw" : "Compare raw")
                            .font(KivoTheme.text(12, weight: .medium))
                            .foregroundStyle(KivoTheme.body)
                    }
                }
            }

            if showRawComparison && !activeRawText.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("YOU SAID")
                        .font(KivoTheme.mono(10, weight: .semibold))
                        .foregroundStyle(KivoTheme.muted)
                    Text("“\(activeRawText)”")
                        .font(KivoTheme.text(14))
                        .foregroundStyle(KivoTheme.muted)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(KivoTheme.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 1))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            ScrollView(showsIndicators: false) {
                if activeTranscriptText.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(container.speech.status == .listening ? "Listening on your iPhone…" : "Your words go here.")
                            .font(container.selectedMode == .code ? KivoTheme.mono(20) : KivoTheme.display(26, weight: .medium))
                            .foregroundStyle(KivoTheme.muted.opacity(0.6))

                        Text(container.selectedMode.subtitle)
                            .font(KivoTheme.text(14))
                            .foregroundStyle(KivoTheme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
                } else {
                    Text(activeTranscriptText)
                        .font(container.selectedMode == .code ? KivoTheme.mono(18) : KivoTheme.display(24, weight: .medium))
                        .tracking(container.selectedMode == .code ? 0 : -0.3)
                        .lineSpacing(5)
                        .foregroundStyle(KivoTheme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 190, maxHeight: .infinity)

            if case .error(let message) = container.speech.status {
                Text(message)
                    .font(KivoTheme.text(12, weight: .medium))
                    .foregroundStyle(KivoTheme.danger)
            }

            Divider().overlay(KivoTheme.hairline)

            HStack(spacing: 10) {
                actionChip(title: "Copy", icon: "doc.on.doc", disabled: activeTranscriptText.isEmpty) {
                    container.copyCurrentText()
                }

                if container.previousCleanedText != nil {
                    actionChip(title: "Undo", icon: "arrow.uturn.backward", disabled: false) {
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
                            .background(KivoTheme.background, in: Capsule())
                            .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                    }
                }

                Spacer()

                if !activeTranscriptText.isEmpty && container.speech.status == .idle {
                    Button {
                        container.clearCanvas()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(KivoTheme.muted)
                            .frame(width: 32, height: 32)
                            .background(KivoTheme.background, in: Circle())
                            .overlay(Circle().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                    }
                    .accessibilityLabel("Clear transcript")
                }
            }
        }
        .padding(18)
        .kivoCard()
    }

    // MARK: - Bottom Voice Capture Dock

    private var captureDock: some View {
        VStack(spacing: 12) {
            if container.speech.isFlowAudioSessionWarm {
                HStack(spacing: 8) {
                    Circle().fill(KivoTheme.verified).frame(width: 7, height: 7)
                    Text("Flow Keyboard session active")
                        .font(KivoTheme.text(12, weight: .medium))
                        .foregroundStyle(KivoTheme.ink)
                    Spacer()
                    Button("End") {
                        container.stopFlowKeyboardSession()
                    }
                    .font(KivoTheme.text(12, weight: .semibold))
                    .foregroundStyle(KivoTheme.muted)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .kivoCard()
            }

            HStack(spacing: 16) {
                if container.speech.status == .listening {
                    Button {
                        container.cancelDictation()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(KivoTheme.ink)
                            .frame(width: 48, height: 48)
                            .background(KivoTheme.surface, in: Circle())
                            .overlay(Circle().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                    }
                    .accessibilityLabel("Discard recording")
                } else {
                    Button {
                        if container.subscriptions.activePlan.canUseFlowKeyboard {
                            container.warmFlowKeyboardSession()
                        } else {
                            container.showPaywall = true
                        }
                    } label: {
                        Image(systemName: "keyboard")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(KivoTheme.ink)
                            .frame(width: 48, height: 48)
                            .background(KivoTheme.surface, in: Circle())
                            .overlay(Circle().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                    }
                    .accessibilityLabel("Warm Flow Keyboard session")
                }

                // Primary Hold-to-Speak or Tap-to-Toggle Kivo Orb
                Button {
                    container.toggleInAppDictation()
                } label: {
                    HStack(spacing: 12) {
                        if container.speech.status == .listening {
                            LiveWaveformView(
                                levels: container.speech.waveformLevels,
                                isActive: true,
                                barColor: KivoTheme.inverseInk,
                                maxHeight: 24
                            )
                            Text(formattedDuration(container.speech.elapsedSeconds))
                                .font(KivoTheme.mono(14, weight: .semibold))
                                .foregroundStyle(KivoTheme.inverseInk)
                        } else if container.speech.status == .processing {
                            ProgressView()
                                .tint(KivoTheme.inverseInk)
                            Text("Cleaning…")
                                .font(KivoTheme.text(15, weight: .semibold))
                                .foregroundStyle(KivoTheme.inverseInk)
                        } else {
                            KivoWaveMarkShape()
                                .fill(KivoTheme.inverseInk)
                                .frame(width: 24, height: 20)
                            Text("Tap or Hold to Speak")
                                .font(KivoTheme.text(15, weight: .semibold))
                                .foregroundStyle(KivoTheme.inverseInk)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background(KivoTheme.ink, in: Capsule())
                    .scaleEffect(container.speech.status == .listening ? 1.02 : 1.0)
                    .animation(KivoTheme.springSnappy, value: container.speech.status == .listening)
                }
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.35)
                        .onChanged { _ in
                            if !isHoldingToSpeak && container.speech.status == .idle {
                                isHoldingToSpeak = true
                                Task { await container.startInAppDictation() }
                            }
                        }
                )
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onEnded { _ in
                            if isHoldingToSpeak {
                                isHoldingToSpeak = false
                                Task { await container.stopInAppDictation() }
                            }
                        }
                )

                Text(container.subscriptions.activeEngineTier.displayName.replacingOccurrences(of: "Kivo ", with: ""))
                    .font(KivoTheme.mono(10, weight: .medium))
                    .foregroundStyle(KivoTheme.muted)
                    .frame(width: 48, height: 48)
                    .background(KivoTheme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(KivoTheme.hairline, lineWidth: 1))
            }

            Text("Dictation stays on your iPhone · Auto-deleted after 30 days")
                .font(KivoTheme.text(11))
                .foregroundStyle(KivoTheme.muted)
        }
    }

    private func actionChip(title: String, icon: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(KivoTheme.text(13, weight: .medium))
                .foregroundStyle(disabled ? KivoTheme.muted.opacity(0.5) : KivoTheme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(KivoTheme.background, in: Capsule())
                .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
        }
        .disabled(disabled)
    }

    private func formattedDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
