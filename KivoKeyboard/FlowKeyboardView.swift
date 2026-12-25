import KivoCore
import SwiftUI

struct FlowKeyboardView: View {
    @Bindable var model: FlowKeyboardModel
    let needsInputModeSwitchKey: Bool

    private let letterRows: [[String]] = [
        ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
        ["z", "x", "c", "v", "b", "n", "m"]
    ]

    private let numberRows: [[String]] = [
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
        ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""],
        [".", ",", "?", "!", "'", "_", "#", "%"]
    ]

    var body: some View {
        VStack(spacing: 8) {
            topFlowBar

            switch model.surface {
            case .voice:
                voiceFlowSurface
            case .letters:
                keyGrid(rows: letterRows, isLetters: true)
            case .numbers:
                keyGrid(rows: numberRows, isLetters: false)
            case .history:
                recentHistoryDrawer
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
                            if model.surface != .voice {
                                model.surface = .voice
                            }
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

            if model.bridgeState.isRecording {
                Button {
                    model.cancelActiveRecording()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(KivoTheme.danger)
                        .frame(width: 28, height: 28)
                        .background(KivoTheme.dangerSoft, in: Circle())
                }
                .buttonStyle(.plain)
            } else if model.lastInsertedCharacterCount > 0 {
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
        VStack(spacing: 8) {
            if !model.hasFullAccess {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 13))
                        .foregroundStyle(KivoTheme.ink)
                    Text("Enable Allow Full Access in iOS Settings so Flow Keyboard links locally with Kivo (0 B uploaded).")
                        .font(KivoTheme.text(11))
                        .foregroundStyle(KivoTheme.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(KivoTheme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else if model.bridgeState.isRecording && !model.bridgeState.livePartialText.isEmpty {
                // Live partial transcription ticker directly inside Flow Keyboard
                HStack(spacing: 6) {
                    Circle().fill(KivoTheme.verified).frame(width: 6, height: 6)
                    Text(model.bridgeState.livePartialText)
                        .font(KivoTheme.text(12, weight: .medium))
                        .foregroundStyle(KivoTheme.ink)
                        .lineLimit(1)
                        .truncationMode(.head)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(KivoTheme.elevated, in: Capsule())
                .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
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
                            levels: Array(repeating: CGFloat(max(0.24, model.bridgeState.audioLevel)), count: 13),
                            isActive: true,
                            barColor: KivoTheme.inverseInk,
                            maxHeight: 30,
                            barWidth: 3.2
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
                            .frame(width: 36, height: 29)
                        Text(primaryButtonTitle)
                            .font(KivoTheme.text(15, weight: .semibold))
                            .foregroundStyle(KivoTheme.inverseInk)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 122)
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
            return "Tap once to warm on-device Flow session"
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

    // MARK: - Recent 30-Day Dictation History Drawer

    private var recentHistoryDrawer: some View {
        Group {
            if model.bridgeState.recentSnippets.isEmpty {
                VStack(spacing: 6) {
                    Text("No recent on-device snippets")
                        .font(KivoTheme.text(13, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                    Text("Dictate in Kivo or Flow Keyboard and tap here to re-insert anytime.")
                        .font(KivoTheme.text(11))
                        .foregroundStyle(KivoTheme.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(16)
                .background(KivoTheme.elevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(model.bridgeState.recentSnippets) { snippet in
                            Button {
                                model.insertSnippet(snippet.text)
                            } label: {
                                HStack(spacing: 10) {
                                    Text(snippet.modeTitle.uppercased())
                                        .font(KivoTheme.mono(9, weight: .bold))
                                        .foregroundStyle(KivoTheme.muted)
                                        .frame(width: 56, alignment: .leading)
                                    Text(snippet.text)
                                        .font(KivoTheme.text(13))
                                        .foregroundStyle(KivoTheme.ink)
                                        .lineLimit(1)
                                    Spacer()
                                    Image(systemName: "arrow.up.left")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(KivoTheme.muted)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(KivoTheme.elevated, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 0.7))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }

    // MARK: - Tactile Monochrome QWERTY & 123 Key Grid

    private func keyGrid(rows: [[String]], isLetters: Bool) -> some View {
        VStack(spacing: 7) {
            ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                HStack(spacing: 4) {
                    if rowIndex == 2 {
                        if isLetters {
                            keyCap(label: model.isShifted ? "⇧" : "⇪", width: 42, dark: model.isShifted) {
                                model.isShifted.toggle()
                            }
                        } else {
                            keyCap(label: "ABC", width: 46) {
                                model.surface = .letters
                            }
                        }
                    }

                    ForEach(row, id: \.self) { char in
                        let display = (isLetters && model.isShifted) ? char.uppercased() : char
                        keyCap(label: display) {
                            model.tapCharacter(display)
                        }
                    }

                    if rowIndex == 2 {
                        keyCap(label: "⌫", width: 42) {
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
                .frame(height: 41)
                .background(dark ? KivoTheme.ink : KivoTheme.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 0.7))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Utility Bar

    private var bottomUtilityRow: some View {
        HStack(spacing: 6) {
            if needsInputModeSwitchKey {
                utilityButton(icon: "globe", active: false, width: 40) {
                    model.onNextKeyboard?()
                }
            }

            // Switch Voice / Letters / Numbers
            if model.surface == .letters {
                Button {
                    model.surface = .numbers
                } label: {
                    Text("123")
                        .font(KivoTheme.text(12, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                        .frame(width: 44, height: 40)
                        .background(KivoTheme.elevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            } else {
                utilityButton(
                    icon: model.surface == .voice ? "keyboard" : "waveform",
                    active: model.surface == .voice,
                    width: 44
                ) {
                    withAnimation(KivoTheme.quickCurve) {
                        model.surface = (model.surface == .voice) ? .letters : .voice
                    }
                }
            }

            utilityButton(
                icon: "clock.arrow.circlepath",
                active: model.surface == .history,
                width: 40
            ) {
                withAnimation(KivoTheme.quickCurve) {
                    model.surface = (model.surface == .history) ? .voice : .history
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

            utilityButton(icon: "delete.left", active: false, width: 42) {
                model.onDeleteBackward?(1)
            }

            Button {
                model.onInsertText?("\n")
            } label: {
                Text("return")
                    .font(KivoTheme.text(13, weight: .semibold))
                    .foregroundStyle(KivoTheme.inverseInk)
                    .frame(width: 64, height: 40)
                    .background(KivoTheme.ink, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func utilityButton(icon: String, active: Bool, width: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(active ? KivoTheme.inverseInk : KivoTheme.ink)
                .frame(width: width, height: 40)
                .background(active ? KivoTheme.ink : KivoTheme.elevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: active ? 0 : 0.8))
        }
        .buttonStyle(.plain)
    }
}
