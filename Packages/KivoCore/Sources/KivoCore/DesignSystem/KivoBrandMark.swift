import SwiftUI

/// Symmetric fluid soundwave icon faithful to Kivo's brand mark on trykivo.space.
public struct KivoWaveMarkShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let sx = rect.width / 120.0
        let sy = rect.height / 100.0
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }

        var path = Path()
        path.move(to: p(8, 50))
        path.addCurve(to: p(17, 34), control1: p(8, 43), control2: p(12, 34))
        path.addCurve(to: p(29, 44), control1: p(23, 34), control2: p(23, 44))
        path.addCurve(to: p(45, 15), control1: p(35, 44), control2: p(36, 15))
        path.addCurve(to: p(60, 44), control1: p(54, 15), control2: p(54, 44))
        path.addCurve(to: p(75, 15), control1: p(66, 44), control2: p(66, 15))
        path.addCurve(to: p(91, 44), control1: p(84, 15), control2: p(85, 44))
        path.addCurve(to: p(103, 34), control1: p(97, 44), control2: p(97, 34))
        path.addCurve(to: p(112, 50), control1: p(108, 34), control2: p(112, 43))
        path.addCurve(to: p(103, 66), control1: p(112, 57), control2: p(108, 66))
        path.addCurve(to: p(91, 56), control1: p(97, 66), control2: p(97, 56))
        path.addCurve(to: p(75, 85), control1: p(85, 56), control2: p(84, 85))
        path.addCurve(to: p(60, 56), control1: p(66, 85), control2: p(66, 56))
        path.addCurve(to: p(45, 85), control1: p(54, 56), control2: p(54, 85))
        path.addCurve(to: p(29, 56), control1: p(36, 85), control2: p(35, 56))
        path.addCurve(to: p(17, 66), control1: p(23, 56), control2: p(23, 66))
        path.addCurve(to: p(8, 50), control1: p(12, 66), control2: p(8, 57))
        path.closeSubpath()
        return path
    }
}

public struct KivoLogoLockup: View {
    public var height: CGFloat
    public var color: Color

    public init(height: CGFloat = 22, color: Color = KivoTheme.ink) {
        self.height = height
        self.color = color
    }

    public var body: some View {
        HStack(spacing: height * 0.36) {
            KivoWaveMarkShape()
                .fill(color)
                .frame(width: height * 1.25, height: height)
            Text("kivo")
                .font(.system(size: height * 1.0, weight: .bold, design: .default))
                .tracking(-0.7)
                .foregroundStyle(color)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kivo")
    }
}

/// Live monochrome audio waveform driven by real-time speech energy levels.
public struct LiveWaveformView: View {
    public var levels: [CGFloat]
    public var isActive: Bool
    public var barColor: Color
    public var maxHeight: CGFloat
    public var barWidth: CGFloat

    public init(
        levels: [CGFloat],
        isActive: Bool,
        barColor: Color = KivoTheme.ink,
        maxHeight: CGFloat = 34,
        barWidth: CGFloat = 3.5
    ) {
        self.levels = levels
        self.isActive = isActive
        self.barColor = barColor
        self.maxHeight = maxHeight
        self.barWidth = barWidth
    }

    public var body: some View {
        HStack(alignment: .center, spacing: barWidth) {
            ForEach(Array(normalizedLevels.enumerated()), id: \.offset) { index, value in
                let half = max(1, CGFloat(normalizedLevels.count) / 2.0)
                let centerWeight = 1.0 - abs(CGFloat(index) - CGFloat(normalizedLevels.count - 1) / 2.0) / half
                let height = isActive
                    ? max(6, min(maxHeight, (0.20 + value * 0.80) * (0.42 + centerWeight * 0.58) * maxHeight))
                    : max(5, (0.16 + centerWeight * 0.32) * maxHeight)
                Capsule(style: .continuous)
                    .fill(barColor.opacity(isActive ? 0.96 : 0.30))
                    .frame(width: barWidth, height: height)
            }
        }
        .frame(height: maxHeight)
        .animation(.easeOut(duration: 0.08), value: levels)
        .animation(KivoTheme.quickCurve, value: isActive)
    }

    private var normalizedLevels: [CGFloat] {
        if levels.count >= 13 { return Array(levels.suffix(13)) }
        let pad = Array(repeating: CGFloat(0.14), count: max(0, 13 - levels.count))
        return pad + levels
    }
}

/// Blinking Kivo insertion caret matching trykivo.space's transcript window.
public struct BlinkingCaretView: View {
    public var height: CGFloat
    @State private var visible = true

    public init(height: CGFloat = 24) {
        self.height = height
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(KivoTheme.ink)
            .frame(width: 2.2, height: height)
            .opacity(visible ? 1 : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
                    visible = false
                }
            }
    }
}
