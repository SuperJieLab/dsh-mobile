/**
 * The visual theme for the C interface direction: semantic color roles, radii, type scales and
 * motion values shared by every screen in this redesign.
 *
 * A color token carries both appearances. Its SwiftUI color resolves the pair through UIKit's
 * dynamic provider, so views never branch on the color scheme themselves. RGBColor exists for
 * the numeric contrast contract; it carries no view or product state.
 */
import SwiftUI
import UIKit
import CoreText

struct RGBColor: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    init(hex: UInt32, alpha: Double = 1) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
        self.alpha = alpha
    }

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// The relative luminance used by WCAG contrast calculations. Inputs are treated as opaque.
    var luminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// Source-over composition, used for a translucent content surface over the page.
    func blended(over background: RGBColor) -> RGBColor {
        let outAlpha = alpha + background.alpha * (1 - alpha)
        guard outAlpha > 0 else { return RGBColor(red: 0, green: 0, blue: 0, alpha: 0) }
        let coverage = background.alpha * (1 - alpha)
        return RGBColor(
            red: (red * alpha + background.red * coverage) / outAlpha,
            green: (green * alpha + background.green * coverage) / outAlpha,
            blue: (blue * alpha + background.blue * coverage) / outAlpha,
            alpha: outAlpha
        )
    }

    /// WCAG 2.x contrast ratio; both sides are treated as opaque colors.
    func contrastRatio(against other: RGBColor) -> Double {
        let light = max(luminance, other.luminance)
        let dark = min(luminance, other.luminance)
        return (light + 0.05) / (dark + 0.05)
    }
}

struct ThemeColor: Equatable {
    let light: RGBColor
    let dark: RGBColor

    init(light: RGBColor, dark: RGBColor) {
        self.light = light
        self.dark = dark
    }

    init(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) {
        self.light = RGBColor(hex: light, alpha: lightAlpha)
        self.dark = RGBColor(hex: dark, alpha: darkAlpha)
    }

    func resolved(_ colorScheme: ColorScheme) -> RGBColor {
        colorScheme == .dark ? dark : light
    }

    func resolved(_ style: UIUserInterfaceStyle) -> RGBColor {
        style == .dark ? dark : light
    }

    /// UIKit's dynamic provider resolves the pair once per trait change.
    var color: Color {
        Color(uiColor: UIColor { traits in
            let value = resolved(traits.userInterfaceStyle)
            return UIColor(red: value.red, green: value.green, blue: value.blue, alpha: value.alpha)
        })
    }
}

struct ThemeResolvedText: Equatable {
    let font: UIFont
    let lineSpacing: CGFloat
}

/// One text role. Base size / line height / weight are the design values; `resolved(for:)`
/// scales them with the system Dynamic Type metrics.
struct ThemeTextStyle: Equatable {
    let baseSize: CGFloat
    let baseLineHeight: CGFloat
    let weight: UIFont.Weight
    let textStyle: UIFont.TextStyle
    let design: UIFontDescriptor.SystemDesign

    func resolved(for category: UIContentSizeCategory) -> ThemeResolvedText {
        let baseFont: UIFont = design == .monospaced
            ? .monospacedSystemFont(ofSize: baseSize, weight: weight)
            : .systemFont(ofSize: baseSize, weight: weight)
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        let metrics = UIFontMetrics(forTextStyle: textStyle)
        let font = metrics.scaledFont(for: baseFont, compatibleWith: traits)
        let targetLineHeight = metrics.scaledValue(for: baseLineHeight, compatibleWith: traits)
        return ThemeResolvedText(font: font, lineSpacing: max(0, targetLineHeight - font.lineHeight))
    }
}

private extension DynamicTypeSize {
    var contentSizeCategory: UIContentSizeCategory {
        switch self {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        @unknown default: .large
        }
    }
}

private struct ThemeFontModifier: ViewModifier {
    let style: ThemeTextStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        let resolved = style.resolved(for: dynamicTypeSize.contentSizeCategory)
        content
            .font(Font(resolved.font as CTFont))
            .lineSpacing(resolved.lineSpacing)
    }
}

extension View {
    /// Apply a theme text role, scaled through the current Dynamic Type category.
    func appFont(_ style: ThemeTextStyle) -> some View {
        modifier(ThemeFontModifier(style: style))
    }
}

enum AppTheme {
    enum Palette {
        static let pageTop = ThemeColor(light: 0xF8FBFF, dark: 0x121D30)
        static let pageBottom = ThemeColor(light: 0xF2F6FD, dark: 0x0B111C)

        /// A 75% white content surface over the light page; solid on the dark page.
        static let surface = ThemeColor(light: 0xFFFFFF, dark: 0x162235, lightAlpha: 0.75)
        /// The opaque fallback when Reduce Transparency is on (surface over pageBottom).
        static let surfaceOpaque = ThemeColor(light: 0xFCFDFE, dark: 0x162235)

        static let ink = ThemeColor(light: 0x152238, dark: 0xF2F7FF)
        static let inkSecondary = ThemeColor(light: 0x52647C, dark: 0xA9B8CF)
        static let inkTertiary = ThemeColor(light: 0x5F728A, dark: 0x9AAAC2)

        static let primaryStart = ThemeColor(light: 0x4160F5, dark: 0x8EA3FF)
        static let primaryEnd = ThemeColor(light: 0x3C59E8, dark: 0x8EA3FF)
        static let onPrimary = ThemeColor(light: 0xFFFFFF, dark: 0x0E1624)

        static let blueWash = ThemeColor(light: 0xE8EEFF, dark: 0x17243B)
        static let infoText = ThemeColor(light: 0x2F4FCB, dark: 0x8EA3FF)

        static let attention = ThemeColor(light: 0x96500E, dark: 0xFFC57D)
        static let attentionSurface = ThemeColor(light: 0xFFF2DF, dark: 0x2A2119)
        static let attentionBorder = ThemeColor(light: 0xEED2B0, dark: 0x5B452A)

        static let success = ThemeColor(light: 0x147A4B, dark: 0x6ED6A8)
        static let successSurface = ThemeColor(light: 0xE8F7EF, dark: 0x122A26)
        static let danger = ThemeColor(light: 0xB42318, dark: 0xFF9B92)
        static let dangerSurface = ThemeColor(light: 0xFEF0EE, dark: 0x2C191C)

        static let contentBorder = ThemeColor(light: 0x7D97BE, dark: 0x9AB4E1, lightAlpha: 0.22, darkAlpha: 0.18)
        static let shadow = ThemeColor(light: 0x1C4488, dark: 0x000000, lightAlpha: 0.16, darkAlpha: 0.45)
    }

    enum Radius {
        static let composer: CGFloat = 28
        static let card: CGFloat = 24
        static let cardLarge: CGFloat = 26
        static let control: CGFloat = 18
    }

    enum Typography {
        static let display = ThemeTextStyle(
            baseSize: 31, baseLineHeight: 34, weight: .heavy,
            textStyle: .largeTitle, design: .default
        )
        static let title = ThemeTextStyle(
            baseSize: 15, baseLineHeight: 22, weight: .semibold,
            textStyle: .subheadline, design: .default
        )
        static let body = ThemeTextStyle(
            baseSize: 16, baseLineHeight: 28, weight: .regular,
            textStyle: .callout, design: .default
        )
        static let label = ThemeTextStyle(
            baseSize: 11, baseLineHeight: 16, weight: .semibold,
            textStyle: .caption2, design: .default
        )
        static let mono = ThemeTextStyle(
            baseSize: 11, baseLineHeight: 18, weight: .medium,
            textStyle: .caption2, design: .monospaced
        )
        static let action = ThemeTextStyle(
            baseSize: 15, baseLineHeight: 20, weight: .semibold,
            textStyle: .subheadline, design: .default
        )
    }

    enum Motion {
        static let press: Animation = .easeOut(duration: 0.12)
    }

    static var primaryFill: LinearGradient {
        LinearGradient(
            colors: [Palette.primaryStart.color, Palette.primaryEnd.color],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
