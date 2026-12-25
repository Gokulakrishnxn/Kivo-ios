import KivoCore
import SwiftUI
import UIKit

struct OnboardingFlowView: View {
    @Environment(AppContainer.self) private var container
    @State private var step: Int = 0
    @State private var isRequestingPermissions = false

    var body: some View {
        ZStack {
            KivoTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    KivoLogoLockup(height: 20)
                    Spacer()
                    HStack(spacing: 6) {
                        ForEach(0..<4, id: \.self) { idx in
                            Capsule()
                                .fill(idx <= step ? KivoTheme.ink : KivoTheme.hairline)
                                .frame(width: idx == step ? 22 : 6, height: 6)
                                .animation(KivoTheme.smoothCurve, value: step)
                        }
                    }
                }
                .padding(.horizontal, KivoTheme.gutter)
                .padding(.top, 16)

                TabView(selection: $step) {
                    welcomeStep.tag(0)
                    permissionsStep.tag(1)
                    keyboardStep.tag(2)
                    planStep.tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(KivoTheme.smoothCurve, value: step)
            }
        }
    }

    // MARK: - Step 0: Welcome

    private var welcomeStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            Spacer()

            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(KivoTheme.surface)
                    .frame(width: 96, height: 96)
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .strokeBorder(KivoTheme.hairline, lineWidth: 1)
                    )
                KivoWaveMarkShape()
                    .fill(KivoTheme.ink)
                    .frame(width: 56, height: 46)
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Don’t type,\njust speak.")
                    .font(KivoTheme.display(42, weight: .bold))
                    .tracking(-1.0)
                    .foregroundStyle(KivoTheme.ink)

                Text("Dictation that stays on your iPhone. Fillers removed, words formatted, zero bytes uploaded, and local history auto-deleted after 30 days.")
                    .font(KivoTheme.text(17))
                    .foregroundStyle(KivoTheme.body)
                    .lineSpacing(3)
            }

            VStack(spacing: 10) {
                privacyFeatureRow(icon: "lock.shield", title: "100% On-Device", detail: "No account, no cloud store, 0 B uploaded")
                privacyFeatureRow(icon: "keyboard", title: "Flow Keyboard", detail: "Speak into Messages, Mail, WhatsApp & more")
                privacyFeatureRow(icon: "calendar.badge.clock", title: "30-Day Auto-Delete", detail: "Local transcripts purge automatically")
            }

            Spacer()

            Button {
                withAnimation(KivoTheme.smoothCurve) { step = 1 }
            } label: {
                Text("Continue")
                    .font(KivoTheme.text(16, weight: .semibold))
                    .foregroundStyle(KivoTheme.inverseInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(KivoTheme.ink, in: Capsule())
            }
            .padding(.bottom, 24)
        }
        .padding(.horizontal, KivoTheme.gutter)
    }

    // MARK: - Step 1: Permissions

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            Spacer()

            Text("On only while\nyou speak.")
                .font(KivoTheme.display(36, weight: .bold))
                .tracking(-0.8)
                .foregroundStyle(KivoTheme.ink)

            Text("Kivo opens the microphone only when you press or hold to dictate, and runs speech recognition strictly on your iPhone.")
                .font(KivoTheme.text(16))
                .foregroundStyle(KivoTheme.body)

            VStack(spacing: 12) {
                permissionCard(
                    title: "Microphone",
                    subtitle: "Audio stays in RAM only — 0 bytes saved to disk",
                    granted: container.speech.microphonePermission == .granted
                )
                permissionCard(
                    title: "On-Device Speech",
                    subtitle: "Converts speech locally with zero cloud upload",
                    granted: container.speech.speechPermission == .granted
                )
            }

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
                    .frame(height: 54)
                    .background(KivoTheme.ink, in: Capsule())
                }

                Button("Skip for now") {
                    withAnimation(KivoTheme.smoothCurve) { step = 2 }
                }
                .font(KivoTheme.text(14, weight: .medium))
                .foregroundStyle(KivoTheme.muted)
            }
            .padding(.bottom, 24)
        }
        .padding(.horizontal, KivoTheme.gutter)
    }

    // MARK: - Step 2: Flow Keyboard Setup

    private var keyboardStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            Spacer()

            Text("Add the\nFlow Keyboard.")
                .font(KivoTheme.display(36, weight: .bold))
                .tracking(-0.8)
                .foregroundStyle(KivoTheme.ink)

            Text("Dictate cleanly directly inside any app on your iPhone. Allow Full Access is used strictly to communicate with Kivo on this device—never to send data over the network.")
                .font(KivoTheme.text(16))
                .foregroundStyle(KivoTheme.body)

            VStack(alignment: .leading, spacing: 14) {
                setupNumberedRow(number: "1", text: "Open iPhone Settings → Keyboards")
                setupNumberedRow(number: "2", text: "Enable Kivo Flow")
                setupNumberedRow(number: "3", text: "Turn on Allow Full Access (on-device link)")
            }
            .padding(18)
            .kivoCard()

            HStack(spacing: 8) {
                Image(systemName: container.isFlowKeyboardInstalledInSystem ? "checkmark.circle.fill" : "keyboard")
                    .foregroundStyle(container.isFlowKeyboardInstalledInSystem ? KivoTheme.verified : KivoTheme.muted)
                Text(container.isFlowKeyboardInstalledInSystem ? "Kivo Flow Keyboard detected" : "You can enable this now or anytime in Settings")
                    .font(KivoTheme.text(13, weight: .medium))
                    .foregroundStyle(container.isFlowKeyboardInstalledInSystem ? KivoTheme.verified : KivoTheme.muted)
            }

            Spacer()

            VStack(spacing: 12) {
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

                Button("Continue") {
                    withAnimation(KivoTheme.smoothCurve) { step = 3 }
                }
                .font(KivoTheme.text(15, weight: .semibold))
                .foregroundStyle(KivoTheme.ink)
                .padding(.vertical, 8)
            }
            .padding(.bottom, 24)
        }
        .padding(.horizontal, KivoTheme.gutter)
    }

    // MARK: - Step 3: Plan Picker

    private var planStep: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Simple, private\nplans.")
                        .font(KivoTheme.display(34, weight: .bold))
                        .tracking(-0.8)
                        .foregroundStyle(KivoTheme.ink)
                    Text("No account required. Everything runs directly on your iPhone.")
                        .font(KivoTheme.text(15))
                        .foregroundStyle(KivoTheme.body)
                }
                .padding(.top, 24)

                PlanCardsStack(onPurchased: {
                    container.completeOnboarding()
                })

                Button {
                    container.completeOnboarding()
                } label: {
                    Text("Start with Free Basic Dictation")
                        .font(KivoTheme.text(15, weight: .medium))
                        .foregroundStyle(KivoTheme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .padding(.bottom, 24)
            }
            .padding(.horizontal, KivoTheme.gutter)
        }
    }

    private func privacyFeatureRow(icon: String, title: String, detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(KivoTheme.ink)
                .frame(width: 36, height: 36)
                .background(KivoTheme.surface, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KivoTheme.text(15, weight: .semibold))
                    .foregroundStyle(KivoTheme.ink)
                Text(detail)
                    .font(KivoTheme.text(13))
                    .foregroundStyle(KivoTheme.muted)
            }
            Spacer()
        }
    }

    private func permissionCard(title: String, subtitle: String, granted: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: granted ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 20))
                .foregroundStyle(granted ? KivoTheme.verified : KivoTheme.muted)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KivoTheme.text(15, weight: .semibold))
                    .foregroundStyle(KivoTheme.ink)
                Text(subtitle)
                    .font(KivoTheme.text(13))
                    .foregroundStyle(KivoTheme.muted)
            }
            Spacer()
        }
        .padding(16)
        .kivoCard()
    }

    private func setupNumberedRow(number: String, text: String) -> some View {
        HStack(spacing: 12) {
            Text(number)
                .font(KivoTheme.mono(13, weight: .semibold))
                .foregroundStyle(KivoTheme.inverseInk)
                .frame(width: 24, height: 24)
                .background(KivoTheme.ink, in: Circle())
            Text(text)
                .font(KivoTheme.text(15, weight: .medium))
                .foregroundStyle(KivoTheme.ink)
        }
    }
}
