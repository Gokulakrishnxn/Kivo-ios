import ActivityKit
import KivoCore
import SwiftUI
import WidgetKit

@main
struct KivoLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        KivoSessionLiveActivity()
    }
}

struct KivoSessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KivoSessionAttributes.self) { context in
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 40, height: 40)
                    KivoWaveMarkShape()
                        .fill(Color.white)
                        .frame(width: 24, height: 19)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("Kivo · \(context.state.modeTitle)")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("ON-DEVICE")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white, in: Capsule())
                    }
                    Text(context.state.statusText)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.75))
                }

                Spacer()

                if context.state.isListening {
                    Text(context.state.startedAt, style: .timer)
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                } else {
                    HStack(spacing: 5) {
                        Circle().fill(Color.green).frame(width: 7, height: 7)
                        Text("0 B")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.green)
                    }
                }
            }
            .padding(16)
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        KivoWaveMarkShape()
                            .fill(Color.white)
                            .frame(width: 22, height: 18)
                        Text(context.state.modeTitle)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.isListening {
                        Text(context.state.startedAt, style: .timer)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                            .padding(.trailing, 4)
                    } else {
                        Text("0 B Cloud")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.green)
                            .padding(.trailing, 4)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.state.statusText)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.84))
                        Spacer()
                        LiveWaveformView(
                            levels: Array(repeating: CGFloat(max(0.2, context.state.audioLevel)), count: 11),
                            isActive: context.state.isListening,
                            barColor: .white,
                            maxHeight: 18,
                            barWidth: 2.6
                        )
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
                }
            } compactLeading: {
                KivoWaveMarkShape()
                    .fill(Color.white)
                    .frame(width: 18, height: 14)
            } compactTrailing: {
                if context.state.isListening {
                    Image(systemName: "waveform")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                } else {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 7, height: 7)
                }
            } minimal: {
                KivoWaveMarkShape()
                    .fill(Color.white)
                    .frame(width: 16, height: 13)
            }
            .keylineTint(.white)
        }
    }
}
