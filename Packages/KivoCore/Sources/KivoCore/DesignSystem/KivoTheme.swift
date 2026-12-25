import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public enum KivoTheme {
    // MARK: - Monochrome Adaptive Palette (trykivo.space)

    public static let background = Color.kivoDynamic(light: 0xFFFFFF, dark: 0x0A0A0B)
    public static let surface = Color.kivoDynamic(light: 0xF5F5F5, dark: 0x161618)
    public static let elevated = Color.kivoDynamic(light: 0xFFFFFF, dark: 0x1E1E21)
    public static let ink = Color.kivoDynamic(light: 0x000000, dark: 0xFFFFFF)
    public static let inverseInk = Color.kivoDynamic(light: 0xFFFFFF, dark: 0x000000)
    public static let body = Color.kivoDynamic(light: 0x4A4A4A, dark: 0xB4B4B8)
    public static let muted = Color.kivoDynamic(light: 0x6B6B6B, dark: 0x8E8E93)
    public static let hairline = Color.kivoDynamic(light: 0xE5E5E5, dark: 0x262628)
    public static let pillTrack = Color.kivoDynamic(light: 0xF1F1F1, dark: 0x1C1C1F)
    public static let verified = Color.kivoDynamic(light: 0x00703C, dark: 0x22C55E)
    public static let verifiedSoft = Color.kivoDynamic(light: 0xE6F4EC, dark: 0x122B1D)
    public static let danger = Color.kivoDynamic(light: 0xC62828, dark: 0xFF453A)

    // MARK: - Radii & Spacing

    public static let cardRadius: CGFloat = 16
    public static let pillRadius: CGFloat = 999
    public static let gutter: CGFloat = 20

    // MARK: - Motion (trykivo.space cubic-bezier(0.22, 1, 0.36, 1))

    public static let smoothCurve = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.28)
    public static let quickCurve = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.18)
    public static let springSnappy = Animation.spring(response: 0.32, dampingFraction: 0.82)

    // MARK: - Typography Helpers

    public static func display(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    public static func text(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    public static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

public extension Color {
    static func kivoDynamic(light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        return Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1.0
            )
        })
        #elseif canImport(AppKit)
        return Color(NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1.0
            )
        })
        #else
        return Color(
            red: Double((light >> 16) & 0xFF) / 255.0,
            green: Double((light >> 8) & 0xFF) / 255.0,
            blue: Double(light & 0xFF) / 255.0
        )
        #endif
    }
}

public struct KivoCardModifier: ViewModifier {
    var elevated: Bool

    public init(elevated: Bool = false) {
        self.elevated = elevated
    }

    public func body(content: Content) -> some View {
        content
            .background(elevated ? KivoTheme.elevated : KivoTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: KivoTheme.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KivoTheme.cardRadius, style: .continuous)
                    .strokeBorder(KivoTheme.hairline, lineWidth: 1)
            )
    }
}

public extension View {
    func kivoCard(elevated: Bool = false) -> some View {
        modifier(KivoCardModifier(elevated: elevated))
    }
}
