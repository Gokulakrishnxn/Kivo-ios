import KivoCore
import SwiftUI

struct FlowKeyboardView: View {
    @Bindable var model: FlowKeyboardModel
    let needsInputModeSwitchKey: Bool

    private let qwertyRows: [[String]] = [
        ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
        ["z", "x", "c", "v", "b", "n", "m"]
    ]

    var body: some View {
        VStack(spacing: 8) {
            topFlowBar

            if model.showQWERTY {
                compactQWERTYPad
            } else {
                voiceFlowSurface
            }

            bottomUtilityRow
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(KivoTheme.surface)
    }

    // MARK: - Top Mode & Undo Strip

    private var topFlowBar: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(DictationMode.allCases) { mode in
                        let isSelected = model.selectedMode == mode
                        Button {
                            model.selectedMode = mode
                        } label: {
                            Text(mode.title)
                                .font(KivoTheme.text(12, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? KivoTheme.inverseInk : KivoTheme.muted)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(isSelected ? KivoTheme.ink : KivoTheme.elevated, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if model.lastInsertedCharacterCount > 0 {
                Button {
                    model.undoLastDictation()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                        .font(KivoTheme.text(11, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(KivoTheme.elevated, in: Capsule())
                        .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Voice Flow Surface

    private var voiceFlowSurface: some View {
        VStack(spacing: 10) {
            if !model.hasFullAccess {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 13))
                        .foregroundStyle(KivoTheme.ink)
                    Text("Enable Allow Full Access in iOS Settings so Flow Keyboard can link with Kivo on-device (0 B uploaded).")
                        .font(KivoTheme.text(11))
                        .foregroundStyle(KivoTheme.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(KivoTheme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.bridgeState.isSessionWarm ? KivoTheme.verified : KivoTheme.muted)
                        .frame(width: 7, height: 7)
                    Text(statusLine)
                        .font(KivoTheme.mono(11, weight: .medium))
                        .foregroundStyle(KivoTheme.body)
                        .lineLimit(1)
                    Spacer()
                    Text("On-Device")
                        .font(KivoTheme.mono(10))
                        .foregroundStyle(KivoTheme.muted)
                }
                .padding(.horizontal, 4)
            }

            Button {
                model.triggerSpeakAction()
            } label: {
                VStack(spacing: 8) {
                    if model.bridgeState.isRecording {
                        LiveWaveformView(
                            levels: Array(repeating: CGFloat(max(0.25, model.bridgeState.audioLevel)), count: 11),
                            isActive: true,
                            barColor: KivoTheme.inverseInk,
                            maxHeight: 28
                        )
                        Text("Tap to Insert Clean Text")
                            .font(KivoTheme.text(14, weight: .semibold))
                            .foregroundStyle(KivoTheme.inverseInk)
                    } else if model.bridgeState.isProcessing {
                        ProgressView().tint(KivoTheme.inverseInk)
                        Text("Cleaning on your iPhone…")
                            .font(KivoTheme.text(13, weight: .medium))
                            .foregroundStyle(KivoTheme.inverseInk)
                    } else {
                        KivoWaveMarkShape()
                            .fill(KivoTheme.inverseInk)
                            .frame(width: 34, height: 28)
                        Text(primaryButtonTitle)
                            .font(KivoTheme.text(15, weight: .semibold))
                            .foregroundStyle(KivoTheme.inverseInk)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 116)
                .background(KivoTheme.ink, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .frame(maxHeight: .infinity)
    }

    private var statusLine: String {
        if !model.bridgeState.activePlan.canUseFlowKeyboard {
            return "Upgrade to Kivo Pro ($3/mo) for Flow Keyboard"
        }
        if !model.bridgeState.isSessionWarm {
            return "Tap below once to start on-device Flow session"
        }
        return model.bridgeState.statusMessage
    }

    private var primaryButtonTitle: String {
        if !model.bridgeState.activePlan.canUseFlowKeyboard {
            return "Unlock Flow Keyboard in Kivo"
        }
        if !model.bridgeState.isSessionWarm {
            return "Enable Flow Session"
        }
        return "Tap to Speak (\(model.selectedMode.title))"
    }

    // MARK: - Compact Monochrome QWERTY Fallback

    private var compactQWERTYPad: some View {
        VStack(spacing: 6) {
            ForEach(Array(qwertyRows.enumerated()), id: \.offset) { rowIndex, row in
                HStack(spacing: 4) {
                    if rowIndex == 2 {
                        keyCap(label: model.isShifted ? "⇧" : "⇪", width: 40, dark: model.isShifted) {
                            model.isShifted.toggle()
                        }
                    }

                    ForEach(row, id: \.self) { char in
                        let display = model.isShifted ? char.uppercased() : char
                        keyCap(label: display) {
                            model.onInsertText?(display)
                            if model.isShifted { model.isShifted = false }
                        }
                    }

                    if rowIndex == 2 {
                        keyCap(label: "⌫", width: 40) {
                            model.onDeleteBackward?(1)
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func keyCap(label: String, width: CGFloat? = nil, dark: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(KivoTheme.text(16, weight: .medium))
                .foregroundStyle(dark ? KivoTheme.inverseInk : KivoTheme.ink)
                .frame(maxWidth: width == nil ? .infinity : width)
                .frame(height: 38)
                .background(dark ? KivoTheme.ink : KivoTheme.elevated, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 0.7))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Utility Bar

    private var bottomUtilityRow: some View {
        HStack(spacing: 6) {
            if needsInputModeSwitchKey {
                utilityButton(icon: "globe", width: 42) {
                    model.onNextKeyboard?()
                }
            }

            utilityButton(icon: model.showQWERTY ? "waveform" : "keyboard", width: 46) {
                withAnimation(KivoTheme.quickCurve) {
                    model.showQWERTY.toggle()
                }
            }

            Button {
                model.onInsertText?(" ")
            } label: {
                Text("space")
                    .font(KivoTheme.text(14, weight: .medium))
                    .foregroundStyle(KivoTheme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(KivoTheme.elevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 0.8))
            }
            .buttonStyle(.plain)

            utilityButton(icon: "delete.left", width: 46) {
                model.onDeleteBackward?(1)
            }

            Button {
                model.onInsertText?("\n")
            } label: {
                Text("return")
                    .font(KivoTheme.text(13, weight: .semibold))
                    .foregroundStyle(KivoTheme.inverseInk)
                    .frame(width: 68, height: 40)
                    .background(KivoTheme.ink, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func utilityButton(icon: String, width: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(KivoTheme.ink)
                .frame(width: width, height: 40)
                .background(KivoTheme.elevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}
