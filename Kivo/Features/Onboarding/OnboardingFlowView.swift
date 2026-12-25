import KivoCore
import SwiftUI
import UIKit

struct OnboardingFlowView: View {
    @Environment(AppContainer.self) private var container
    @State private var step: Int = 0
    @State private var isRequestingPermissions = false
    @State private var demoPhase: Int = 0
    @State private var demoMode: DictationMode = .message

    private let demoSamples: [(mode: DictationMode, raw: String, cleaned: String)] = [
        (.message, "um can you send me the the notes after the meeting", "Can you send me the notes after the meeting"),
        (.email, "hi Maya umm the the launch plan is ready thanks Alex", "Hi Maya,\n\nThe launch plan is ready.\n\nThanks,\nAlex"),
        (.code, "snake case user id equals fetch open paren x close paren", "user_id = fetch(x)")
    ]

    var body: some View {
        ZStack {
            KivoTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    KivoLogoLockup(height: 21)
                    Spacer()
                    HStack(spacing: 6) {
                        #if DEBUG
                        let totalSteps = 3
                        #else
                        let totalSteps = 4
                        #endif
                        ForEach(0..<totalSteps, id: \.self) { idx in
                            Capsule()
                                .fill(idx <= step ? KivoTheme.ink : KivoTheme.hairline)
                                .frame(width: idx == step ? 24 : 6, height: 6)
                                .animation(KivoTheme.smoothCurve, value: step)
                        }
                    }
                }
                .padding(.horizontal, KivoTheme.gutter)
                .padding(.top, 16)
                .padding(.bottom, 8)

                TabView(selection: $step) {
                    welcomeStep.tag(0)
                    permissionsStep.tag(1)
                    keyboardStep.tag(2)
                    #if !DEBUG
                    planStep.tag(3)
                    #endif
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(KivoTheme.smoothCurve, value: step)
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_400_000_000)
                withAnimation(KivoTheme.smoothCurve) {
                    demoPhase = (demoPhase + 1) % demoSamples.count
                    demoMode = demoSamples[demoPhase].mode
                }
            }
        }
    }

    // MARK: - Step 0: Editorial Hero + Live Kivo Demo

    private var welcomeStep: some View {
        let sample = demoSamples[demoPhase]

        return VStack(alignment: .leading, spacing: 20) {
            Spacer(minLength: 8)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Circle().fill(KivoTheme.verified).frame(width: 7, height: 7)
                    Text("ON-DEVICE · 0 BYTES UPLOADED")
                        .font(KivoTheme.mono(10, weight: .semibold))
                        .foregroundStyle(KivoTheme.muted)
                }

                Text("Don’t type,\njust speak.")
                    .font(KivoTheme.display(44, weight: .bold))
                    .tracking(-1.3)
                    .foregroundStyle(KivoTheme.ink)
                    .lineSpacing(-2)

                Text("Dictation that stays on your iPhone. Cleaned-up text across every app, private meeting notes, and automatic 30-day deletion.")
                    .font(KivoTheme.text(16))
                    .foregroundStyle(KivoTheme.body)
                    .lineSpacing(3)
            }

            // Live trykivo.space-inspired frosted transformation card
            ZStack {
                KivoAmbientBackdrop(intensity: 0.34)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(KivoTheme.hairline, lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        HStack(spacing: 5) {
                            ForEach(demoSamples, id: \.mode) { item in
                                Text(item.mode.title)
                                    .font(KivoTheme.text(11, weight: item.mode == sample.mode ? .semibold : .medium))
                                    .foregroundStyle(item.mode == sample.mode ? KivoTheme.inverseInk : KivoTheme.muted)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(item.mode == sample.mode ? KivoTheme.ink : Color.clear, in: Capsule())
                            }
                        }
                        Spacer()
                        KivoWaveMarkShape()
                            .fill(KivoTheme.ink)
                            .frame(width: 20, height: 16)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("YOU SAY")
                            .font(KivoTheme.mono(9, weight: .semibold))
                            .foregroundStyle(KivoTheme.muted)
                        Text("“\(sample.raw)”")
                            .font(KivoTheme.text(13))
                            .foregroundStyle(KivoTheme.muted)
                            .lineLimit(2)
                    }

                    Divider().overlay(KivoTheme.hairline)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 4) {
                            Text(sample.cleaned)
                                .font(sample.mode == .code ? KivoTheme.mono(16, weight: .medium) : KivoTheme.display(19, weight: .semibold))
                                .foregroundStyle(KivoTheme.ink)
                                .lineSpacing(3)
                            BlinkingCaretView(height: 18)
                        }
                    }
                    .frame(minHeight: 54, alignment: .topLeading)
                    .id(demoPhase)
                    .transition(.opacity.combined(with: .offset(y: 4)))
                }
                .padding(18)
                .background(KivoTheme.elevated.opacity(0.92), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 1))
                .padding(12)
            }
            .frame(height: 230)

            HStack(spacing: 8) {
                miniGuaranteePill(icon: "lock.shield", label: "No Cloud")
                miniGuaranteePill(icon: "keyboard", label: "Flow Keyboard")
                miniGuaranteePill(icon: "calendar.badge.clock", label: "30d Auto-Purge")
            }

            Spacer(minLength: 10)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(KivoTheme.smoothCurve) { step = 1 }
            } label: {
                Text("Get Started")
                    .font(KivoTheme.text(16, weight: .semibold))
                    .foregroundStyle(KivoTheme.inverseInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(KivoTheme.ink, in: Capsule())
            }
            .padding(.bottom, 22)
        }
        .padding(.horizontal, KivoTheme.gutter)
    }

    // MARK: - Step 1: On-Device Permissions

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer(minLength: 12)

            VStack(alignment: .leading, spacing: 10) {
                Text("On only while\nyou speak.")
                    .font(KivoTheme.display(38, weight: .bold))
                    .tracking(-1.0)
                    .foregroundStyle(KivoTheme.ink)

                Text("Kivo opens the microphone only when you press to speak and processes every word on your iPhone. Audio is kept in RAM only—0 bytes saved to disk.")
                    .font(KivoTheme.text(16))
                    .foregroundStyle(KivoTheme.body)
                    .lineSpacing(3)
            }

            VStack(spacing: 12) {
                permissionCard(
                    icon: "mic.fill",
                    title: "Microphone",
                    subtitle: "Closes immediately when you stop speaking",
                    granted: container.speech.microphonePermission == .granted
                )
                permissionCard(
                    icon: "waveform",
                    title: "On-Device Speech",
                    subtitle: "Runs locally with zero bytes uploaded",
                    granted: container.speech.speechPermission == .granted
                )
            }

            // Compact privacy table teaser
            HStack(spacing: 0) {
                statBlock(value: "0 B", label: "Audio uploaded")
                Divider().frame(height: 28).overlay(KivoTheme.hairline)
                statBlock(value: "0 B", label: "Audio on disk")
                Divider().frame(height: 28).overlay(KivoTheme.hairline)
                statBlock(value: "30d", label: "Auto-delete")
            }
            .padding(.vertical, 14)
            .kivoCard()

            Spacer()

            VStack(spacing: 12) {
                Button {
                    isRequestingPermissions = true
                    Task {
                        _ = await container.speech.requestPermissions()
                        isRequestingPermissions = false
                        withAnimation(KivoTheme.smoothCurve) { step = 2 }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if isRequestingPermissions {
                            ProgressView().tint(KivoTheme.inverseInk)
                        }
                        Text(container.speech.microphonePermission == .granted && container.speech.speechPermission == .granted ? "Continue" : "Allow On-Device Access")
                            .font(KivoTheme.text(16, weight: .semibold))
                    }
                    .foregroundStyle(KivoTheme.inverseInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(KivoTheme.ink, in: Capsule())
                }

                Button("Set up later") {
                    withAnimation(KivoTheme.smoothCurve) { step = 2 }
                }
                .font(KivoTheme.text(14, weight: .medium))
                .foregroundStyle(KivoTheme.muted)
            }
            .padding(.bottom, 22)
        }
        .padding(.horizontal, KivoTheme.gutter)
    }

    // MARK: - Step 2: Flow Keyboard Preview & Setup

    private var keyboardStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer(minLength: 8)

            VStack(alignment: .leading, spacing: 10) {
                Text("Speak in\nevery app.")
                    .font(KivoTheme.display(38, weight: .bold))
                    .tracking(-1.0)
                    .foregroundStyle(KivoTheme.ink)

                Text("Switch to Kivo Flow Keyboard in Messages, Mail, WhatsApp, or Notes. Allow Full Access is strictly for local on-device IPC—zero network traffic.")
                    .font(KivoTheme.text(15))
                    .foregroundStyle(KivoTheme.body)
                    .lineSpacing(3)
            }

            // Miniature Flow Keyboard visual preview
            VStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(["Standard", "Message", "Email", "Notes"], id: \.self) { label in
                        Text(label)
                            .font(KivoTheme.text(10, weight: label == "Message" ? .semibold : .medium))
                            .foregroundStyle(label == "Message" ? KivoTheme.inverseInk : KivoTheme.muted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(label == "Message" ? KivoTheme.ink : KivoTheme.background, in: Capsule())
                    }
                    Spacer()
                    Text("Undo")
                        .font(KivoTheme.text(10, weight: .medium))
                        .foregroundStyle(KivoTheme.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(KivoTheme.background, in: Capsule())
                }

                HStack(spacing: 10) {
                    KivoWaveMarkShape()
                        .fill(KivoTheme.inverseInk)
                        .frame(width: 26, height: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tap to Speak (Message)")
                            .font(KivoTheme.text(13, weight: .semibold))
                            .foregroundStyle(KivoTheme.inverseInk)
                        Text("On-Device · 0 B Uploaded")
                            .font(KivoTheme.mono(10))
                            .foregroundStyle(KivoTheme.inverseInk.opacity(0.7))
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .frame(height: 62)
                .background(KivoTheme.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(12)
            .kivoCard()

            VStack(alignment: .leading, spacing: 12) {
                setupNumberedRow(number: "1", text: "Settings → Keyboards → Enable Kivo Flow")
                setupNumberedRow(number: "2", text: "Turn on Allow Full Access (on-device link)")
                setupNumberedRow(number: "3", text: "Hold 🌐 in any app to switch to Kivo")
            }
            .padding(16)
            .kivoCard()

            HStack(spacing: 8) {
                Image(systemName: container.isFlowKeyboardInstalledInSystem ? "checkmark.circle.fill" : "keyboard")
                    .foregroundStyle(container.isFlowKeyboardInstalledInSystem ? KivoTheme.verified : KivoTheme.muted)
                Text(container.isFlowKeyboardInstalledInSystem ? "Kivo Flow Keyboard is enabled" : "You can enable this now or anytime in Settings")
                    .font(KivoTheme.text(13, weight: .medium))
                    .foregroundStyle(container.isFlowKeyboardInstalledInSystem ? KivoTheme.verified : KivoTheme.muted)
            }

            Spacer()

            VStack(spacing: 10) {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("Open Keyboard Settings")
                        .font(KivoTheme.text(16, weight: .semibold))
                        .foregroundStyle(KivoTheme.inverseInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(KivoTheme.ink, in: Capsule())
                }

                #if DEBUG
                Button {
                    container.completeOnboarding()
                } label: {
                    Text("Start Testing Kivo (All Features Unlocked)")
                        .font(KivoTheme.text(15, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                        .padding(.vertical, 10)
                }
                #else
                Button("Continue") {
                    withAnimation(KivoTheme.smoothCurve) { step = 3 }
                }
                .font(KivoTheme.text(15, weight: .semibold))
                .foregroundStyle(KivoTheme.ink)
                .padding(.vertical, 8)
                #endif
            }
            .padding(.bottom, 22)
        }
        .padding(.horizontal, KivoTheme.gutter)
    }

    // MARK: - Step 3: Plans

    private var planStep: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Simple, private\nplans.")
                        .font(KivoTheme.display(34, weight: .bold))
                        .tracking(-0.9)
                        .foregroundStyle(KivoTheme.ink)
                    Text("No account required. Dictation stays on your iPhone across every tier.")
                        .font(KivoTheme.text(14))
                        .foregroundStyle(KivoTheme.body)
                }
                .padding(.top, 16)

                PlanCardsStack(onPurchased: {
                    container.completeOnboarding()
                })

                Button {
                    container.completeOnboarding()
                } label: {
                    Text("Continue with Free Basic Dictation")
                        .font(KivoTheme.text(14, weight: .medium))
                        .foregroundStyle(KivoTheme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .padding(.bottom, 26)
            }
            .padding(.horizontal, KivoTheme.gutter)
        }
    }

    private func miniGuaranteePill(icon: String, label: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(label)
                .font(KivoTheme.text(11, weight: .medium))
        }
        .foregroundStyle(KivoTheme.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(KivoTheme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
    }

    private func permissionCard(icon: String, title: String, subtitle: String, granted: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(granted ? KivoTheme.verified : KivoTheme.ink)
                .frame(width: 40, height: 40)
                .background(granted ? KivoTheme.verifiedSoft : KivoTheme.background, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KivoTheme.text(15, weight: .semibold))
                    .foregroundStyle(KivoTheme.ink)
                Text(subtitle)
                    .font(KivoTheme.text(13))
                    .foregroundStyle(KivoTheme.muted)
            }
            Spacer()
            Image(systemName: granted ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 20))
                .foregroundStyle(granted ? KivoTheme.verified : KivoTheme.hairline)
        }
        .padding(16)
        .kivoCard()
    }

    private func statBlock(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(KivoTheme.mono(15, weight: .bold))
                .foregroundStyle(KivoTheme.verified)
            Text(label)
                .font(KivoTheme.text(11))
                .foregroundStyle(KivoTheme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func setupNumberedRow(number: String, text: String) -> some View {
        HStack(spacing: 12) {
            Text(number)
                .font(KivoTheme.mono(12, weight: .bold))
                .foregroundStyle(KivoTheme.inverseInk)
                .frame(width: 24, height: 24)
                .background(KivoTheme.ink, in: Circle())
            Text(text)
                .font(KivoTheme.text(14, weight: .medium))
                .foregroundStyle(KivoTheme.ink)
        }
    }
}
