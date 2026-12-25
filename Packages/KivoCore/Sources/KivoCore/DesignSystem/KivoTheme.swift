import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public enum KivoTheme {
    // MARK: - Monochrome Adaptive Palette (trykivo.space)

    public static let background = Color.kivoDynamic(light: 0xFFFFFF, dark: 0x09090B)
    public static let canvas = Color.kivoDynamic(light: 0xF7F7F5, dark: 0x101012)
    public static let surface = Color.kivoDynamic(light: 0xF4F4F2, dark: 0x161619)
    public static let elevated = Color.kivoDynamic(light: 0xFFFFFF, dark: 0x1F1F23)
    public static let ink = Color.kivoDynamic(light: 0x0A0A0B, dark: 0xFAFAFA)
    public static let inverseInk = Color.kivoDynamic(light: 0xFFFFFF, dark: 0x0A0A0B)
    public static let body = Color.kivoDynamic(light: 0x454548, dark: 0xB8B8BE)
    public static let muted = Color.kivoDynamic(light: 0x6E6E73, dark: 0x8E8E93)
    public static let hairline = Color.kivoDynamic(light: 0xE6E6E4, dark: 0x27272B)
    public static let pillTrack = Color.kivoDynamic(light: 0xEFEFED, dark: 0x1B1B1F)
    public static let verified = Color.kivoDynamic(light: 0x00703C, dark: 0x22C55E)
    public static let verifiedSoft = Color.kivoDynamic(light: 0xE7F5EE, dark: 0x10291B)
    public static let danger = Color.kivoDynamic(light: 0xC62828, dark: 0xFF453A)
    public static let dangerSoft = Color.kivoDynamic(light: 0xFDECEC, dark: 0x2C1414)

    // Subtle atmospheric sky-orb tints borrowed directly from trykivo.space demo canvas
    public static let orbLavender = Color.kivoDynamic(light: 0xC9B8FF, dark: 0x4A3A7A)
    public static let orbPeach = Color.kivoDynamic(light: 0xFFC59A, dark: 0x6E4832)
    public static let orbSky = Color.kivoDynamic(light: 0xA9D8FF, dark: 0x2B4F70)

    // MARK: - Radii & Spacing

    public static let cardRadius: CGFloat = 20
    public static let innerRadius: CGFloat = 13
    public static let pillRadius: CGFloat = 999
    public static let gutter: CGFloat = 20

    // MARK: - Motion (trykivo.space cubic-bezier(0.22, 1, 0.36, 1))

    public static let smoothCurve = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.30)
    public static let quickCurve = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.18)
    public static let springSnappy = Animation.spring(response: 0.32, dampingFraction: 0.78)
    public static let springBouncy = Animation.spring(response: 0.42, dampingFraction: 0.70)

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

/// Subtle soft atmospheric studio surface inspired by trykivo.space's frosted glass hero cards.
public struct KivoAmbientBackdrop: View {
    public var intensity: Double

    public init(intensity: Double = 0.24) {
        self.intensity = intensity
    }

    public var body: some View {
        ZStack {
            KivoTheme.canvas
            RadialGradient(
                colors: [KivoTheme.orbLavender.opacity(intensity), .clear],
                center: UnitPoint(x: 0.08, y: 0.05),
                startRadius: 10,
                endRadius: 240
            )
            RadialGradient(
                colors: [KivoTheme.orbPeach.opacity(intensity * 0.85), .clear],
                center: UnitPoint(x: 0.95, y: 0.92),
                startRadius: 10,
                endRadius: 220
            )
            RadialGradient(
                colors: [KivoTheme.orbSky.opacity(intensity * 0.65), .clear],
                center: UnitPoint(x: 0.82, y: 0.10),
                startRadius: 10,
                endRadius: 190
            )
        }
    }
}

public struct KivoCardModifier: ViewModifier {
    var elevated: Bool
    var radius: CGFloat

    public init(elevated: Bool = false, radius: CGFloat = KivoTheme.cardRadius) {
        self.elevated = elevated
        self.radius = radius
    }

    public func body(content: Content) -> some View {
        content
            .background(elevated ? KivoTheme.elevated : KivoTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(KivoTheme.hairline, lineWidth: 1)
            )
            .shadow(color: elevated ? Color.black.opacity(0.05) : .clear, radius: 14, y: 6)
    }
}

public extension View {
    func kivoCard(elevated: Bool = false, radius: CGFloat = KivoTheme.cardRadius) -> some View {
        modifier(KivoCardModifier(elevated: elevated, radius: radius))
    }
}
