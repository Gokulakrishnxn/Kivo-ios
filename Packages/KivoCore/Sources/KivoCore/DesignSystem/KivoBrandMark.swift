import SwiftUI

/// Symmetric fluid soundwave icon faithful to Kivo's brand mark on trykivo.space.
public struct KivoWaveMarkShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        // Original viewBox width: 120 (8...112), height: 100 (15...85)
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

    public init(height: CGFloat = 22) {
        self.height = height
    }

    public var body: some View {
        HStack(spacing: height * 0.36) {
            KivoWaveMarkShape()
                .fill(KivoTheme.ink)
                .frame(width: height * 1.25, height: height)
            Text("kivo")
                .font(.system(size: height * 0.98, weight: .bold, design: .default))
                .tracking(-0.6)
                .foregroundStyle(KivoTheme.ink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kivo")
    }
}

/// Live monochrome audio waveform driven by speech energy levels.
public struct LiveWaveformView: View {
    public var levels: [CGFloat]
    public var isActive: Bool
    public var barColor: Color
    public var maxHeight: CGFloat

    public init(
        levels: [CGFloat],
        isActive: Bool,
        barColor: Color = KivoTheme.ink,
        maxHeight: CGFloat = 34
    ) {
        self.levels = levels
        self.isActive = isActive
        self.barColor = barColor
        self.maxHeight = maxHeight
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 3.5) {
            ForEach(Array(normalizedLevels.enumerated()), id: \.offset) { index, value in
                let centerWeight = 1.0 - abs(CGFloat(index) - CGFloat(normalizedLevels.count - 1) / 2.0) / max(1, CGFloat(normalizedLevels.count) / 2.0)
                let height = isActive
                    ? max(6, min(maxHeight, (0.22 + value * 0.78) * (0.45 + centerWeight * 0.55) * maxHeight))
                    : max(5, (0.18 + centerWeight * 0.34) * maxHeight)
                Capsule(style: .continuous)
                    .fill(barColor.opacity(isActive ? 0.95 : 0.32))
                    .frame(width: 3.5, height: height)
            }
        }
        .frame(height: maxHeight)
        .animation(.easeOut(duration: 0.09), value: levels)
        .animation(KivoTheme.quickCurve, value: isActive)
    }

    private var normalizedLevels: [CGFloat] {
        if levels.count >= 11 { return Array(levels.suffix(11)) }
        let pad = Array(repeating: CGFloat(0.15), count: max(0, 11 - levels.count))
        return pad + levels
    }
}
