import SwiftUI
import UIKit
import XCTest

@testable import DshMobile

final class AppThemeTests: XCTestCase {

    func testLightContrastPairs() {
        assertContrastPairs(for: .light, minimum: 4.5)
    }

    func testDarkContrastPairs() {
        assertContrastPairs(for: .dark, minimum: 6.0)
    }

    func testPaletteMatchesApprovedTokens() {
        for scheme in [ColorScheme.light, .dark] {
            XCTAssertEqual(actualPalette(for: scheme), expectedPalette(for: scheme),
                           "\(scheme) palette drifted from the approved token table")
        }
    }

    func testThemeColorDefaultsToLightForUnspecifiedStyle() {
        XCTAssertEqual(AppTheme.Palette.ink.resolved(UIUserInterfaceStyle.unspecified),
                       AppTheme.Palette.ink.light)
        XCTAssertEqual(AppTheme.Palette.ink.resolved(UIUserInterfaceStyle.dark),
                       AppTheme.Palette.ink.dark)
    }

    func testActionPressFeedbackRespectsReduceMotion() {
        XCTAssertEqual(ActionFeedback.scale(isPressed: false, reduceMotion: false), 1)
        XCTAssertEqual(ActionFeedback.scale(isPressed: true, reduceMotion: false), 0.98)
        XCTAssertEqual(ActionFeedback.scale(isPressed: true, reduceMotion: true), 1)

        XCTAssertEqual(ActionFeedback.opacity(isPressed: false, isEnabled: true), 1)
        XCTAssertEqual(ActionFeedback.opacity(isPressed: true, isEnabled: true), 0.92)
        XCTAssertEqual(ActionFeedback.opacity(isPressed: false, isEnabled: false), 0.45)
    }

    func testTypographyBaseMetrics() {
        let display = AppTheme.Typography.display
        XCTAssertEqual(display.baseSize, 31)
        XCTAssertEqual(display.baseLineHeight, 34)
        XCTAssertEqual(display.weight, .heavy)

        let title = AppTheme.Typography.title
        XCTAssertEqual(title.baseSize, 15)
        XCTAssertEqual(title.baseLineHeight, 22)
        XCTAssertEqual(title.weight, .semibold)

        let body = AppTheme.Typography.body
        XCTAssertEqual(body.baseSize, 16)
        XCTAssertEqual(body.baseLineHeight, 28)
        XCTAssertEqual(body.weight, .regular)

        let label = AppTheme.Typography.label
        XCTAssertEqual(label.baseSize, 11)
        XCTAssertEqual(label.baseLineHeight, 16)
        XCTAssertEqual(label.weight, .semibold)

        let mono = AppTheme.Typography.mono
        XCTAssertEqual(mono.baseSize, 11)
        XCTAssertEqual(mono.baseLineHeight, 18)
        XCTAssertEqual(mono.weight, .medium)
        XCTAssertEqual(mono.design, .monospaced)

        let action = AppTheme.Typography.action
        XCTAssertEqual(action.baseSize, 15)
        XCTAssertEqual(action.baseLineHeight, 20)
        XCTAssertEqual(action.weight, .semibold)
    }

    func testTypographyScalesAtAccessibilitySizes() {
        let style = AppTheme.Typography.body
        let regular = style.resolved(for: .large)
        let accessibility = style.resolved(for: .accessibilityExtraLarge)

        XCTAssertGreaterThan(accessibility.font.pointSize, regular.font.pointSize)

        let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraLarge)
        let metrics = UIFontMetrics(forTextStyle: style.textStyle)
        let baseFont = UIFont.systemFont(ofSize: style.baseSize, weight: style.weight)
        let expectedFont = metrics.scaledFont(for: baseFont, compatibleWith: traits)
        XCTAssertEqual(accessibility.font.pointSize, expectedFont.pointSize, accuracy: 0.01)

        let expectedLineHeight = metrics.scaledValue(for: CGFloat(style.baseLineHeight), compatibleWith: traits)
        let expectedSpacing = max(0, expectedLineHeight - expectedFont.lineHeight)
        XCTAssertEqual(accessibility.lineSpacing, expectedSpacing, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(accessibility.lineSpacing, 0)
    }

    /// 字重要用 UIKit 的命名档位，不是把设计稿的 650 / 760 直接当 rawValue。
    /// 这里读解析后的字体描述符，确认 semibold / heavy 真的落在不同档位。
    func testTypographyResolvesNamedWeights() {
        for (style, expectedWeight) in [
            (AppTheme.Typography.display, UIFont.Weight.heavy),
            (AppTheme.Typography.title, UIFont.Weight.semibold),
            (AppTheme.Typography.body, UIFont.Weight.regular),
            (AppTheme.Typography.label, UIFont.Weight.semibold),
            (AppTheme.Typography.mono, UIFont.Weight.medium),
            (AppTheme.Typography.action, UIFont.Weight.semibold),
        ] {
            let resolved = style.resolved(for: .large).font
            let expected = UIFont.systemFont(ofSize: style.baseSize, weight: expectedWeight)
            XCTAssertEqual(weight(of: resolved), weight(of: expected), accuracy: 0.01)
        }
    }

    private func assertContrastPairs(for scheme: ColorScheme, minimum: Double) {
        let palette = expectedPalette(for: scheme)
        let surface = compositedSurface(palette)
        let backgrounds: [(String, RGBColor)] = [
            ("pageTop", palette["pageTop"]!),
            ("pageBottom", palette["pageBottom"]!),
            ("surface", surface),
            ("surfaceOpaque", palette["surfaceOpaque"]!),
        ]
        let foregrounds: [(String, RGBColor)] = [
            ("ink", palette["ink"]!),
            ("inkSecondary", palette["inkSecondary"]!),
            ("inkTertiary", palette["inkTertiary"]!),
        ]
        for (name, foreground) in foregrounds {
            for (backgroundName, background) in backgrounds {
                let ratio = foreground.contrastRatio(against: background)
                XCTAssertGreaterThanOrEqual(ratio, minimum,
                                            "\(scheme) \(name) on \(backgroundName): \(ratio)")
            }
        }

        let paired: [(String, String, String)] = [
            ("onPrimary/primaryStart", "onPrimary", "primaryStart"),
            ("onPrimary/primaryEnd", "onPrimary", "primaryEnd"),
            ("infoText/blueWash", "infoText", "blueWash"),
            ("attention/attentionSurface", "attention", "attentionSurface"),
            ("success/successSurface", "success", "successSurface"),
            ("danger/dangerSurface", "danger", "dangerSurface"),
        ]
        for (name, foregroundName, backgroundName) in paired {
            let ratio = palette[foregroundName]!.contrastRatio(against: palette[backgroundName]!)
            XCTAssertGreaterThanOrEqual(ratio, minimum, "\(scheme) \(name): \(ratio)")
        }
    }

    private func compositedSurface(_ palette: [String: RGBColor]) -> RGBColor {
        let surface = palette["surface"]!
        return surface.alpha < 1
            ? surface.blended(over: palette["pageBottom"]!)
            : surface
    }

    private func actualPalette(for scheme: ColorScheme) -> [String: RGBColor] {
        let p = AppTheme.Palette.self
        return [
            "pageTop": p.pageTop.resolved(scheme),
            "pageBottom": p.pageBottom.resolved(scheme),
            "surface": p.surface.resolved(scheme),
            "surfaceOpaque": p.surfaceOpaque.resolved(scheme),
            "ink": p.ink.resolved(scheme),
            "inkSecondary": p.inkSecondary.resolved(scheme),
            "inkTertiary": p.inkTertiary.resolved(scheme),
            "primaryStart": p.primaryStart.resolved(scheme),
            "primaryEnd": p.primaryEnd.resolved(scheme),
            "onPrimary": p.onPrimary.resolved(scheme),
            "blueWash": p.blueWash.resolved(scheme),
            "infoText": p.infoText.resolved(scheme),
            "attention": p.attention.resolved(scheme),
            "attentionSurface": p.attentionSurface.resolved(scheme),
            "attentionBorder": p.attentionBorder.resolved(scheme),
            "success": p.success.resolved(scheme),
            "successSurface": p.successSurface.resolved(scheme),
            "danger": p.danger.resolved(scheme),
            "dangerSurface": p.dangerSurface.resolved(scheme),
            "contentBorder": p.contentBorder.resolved(scheme),
            "shadow": p.shadow.resolved(scheme),
        ]
    }

    /// Literal expected values copied from the approved token table. Contrast checks below read
    /// this table rather than the production palette, so another accessible color cannot pass
    /// by silently replacing an approved token.
    private func expectedPalette(for scheme: ColorScheme) -> [String: RGBColor] {
        if scheme == .dark {
            return [
                "pageTop": rgb(0x121D30),
                "pageBottom": rgb(0x0B111C),
                "surface": rgb(0x162235),
                "surfaceOpaque": rgb(0x162235),
                "ink": rgb(0xF2F7FF),
                "inkSecondary": rgb(0xA9B8CF),
                "inkTertiary": rgb(0x9AAAC2),
                "primaryStart": rgb(0x8EA3FF),
                "primaryEnd": rgb(0x8EA3FF),
                "onPrimary": rgb(0x0E1624),
                "blueWash": rgb(0x17243B),
                "infoText": rgb(0x8EA3FF),
                "attention": rgb(0xFFC57D),
                "attentionSurface": rgb(0x2A2119),
                "attentionBorder": rgb(0x5B452A),
                "success": rgb(0x6ED6A8),
                "successSurface": rgb(0x122A26),
                "danger": rgb(0xFF9B92),
                "dangerSurface": rgb(0x2C191C),
                "contentBorder": rgb(0x9AB4E1, 0.18),
                "shadow": rgb(0x000000, 0.45),
            ]
        }
        return [
            "pageTop": rgb(0xF8FBFF),
            "pageBottom": rgb(0xF2F6FD),
            "surface": rgb(0xFFFFFF, 0.75),
            "surfaceOpaque": rgb(0xFCFDFE),
            "ink": rgb(0x152238),
            "inkSecondary": rgb(0x52647C),
            "inkTertiary": rgb(0x5F728A),
            "primaryStart": rgb(0x4160F5),
            "primaryEnd": rgb(0x3C59E8),
            "onPrimary": rgb(0xFFFFFF),
            "blueWash": rgb(0xE8EEFF),
            "infoText": rgb(0x2F4FCB),
            "attention": rgb(0x96500E),
            "attentionSurface": rgb(0xFFF2DF),
            "attentionBorder": rgb(0xEED2B0),
            "success": rgb(0x147A4B),
            "successSurface": rgb(0xE8F7EF),
            "danger": rgb(0xB42318),
            "dangerSurface": rgb(0xFEF0EE),
            "contentBorder": rgb(0x7D97BE, 0.22),
            "shadow": rgb(0x1C4488, 0.16),
        ]
    }

    private func rgb(_ hex: UInt32, _ alpha: Double = 1) -> RGBColor {
        RGBColor(hex: hex, alpha: alpha)
    }

    private func weight(of font: UIFont) -> CGFloat {
        let traits = font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        return (traits?[.weight] as? NSNumber)?.doubleValue ?? -1
    }
}
