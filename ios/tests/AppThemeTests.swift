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
            (AppTheme.Typography.mono, UIFont.Weight.medium),
        ] {
            let resolved = style.resolved(for: .large).font
            let expected = UIFont.systemFont(ofSize: style.baseSize, weight: expectedWeight)
            XCTAssertEqual(weight(of: resolved), weight(of: expected), accuracy: 0.01)
        }
    }

    private func assertContrastPairs(for scheme: ColorScheme, minimum: Double) {
        let palette = AppTheme.Palette.self
        let surface = compositedSurface(for: scheme)
        let backgrounds: [(String, RGBColor)] = [
            ("pageTop", palette.pageTop.resolved(scheme)),
            ("pageBottom", palette.pageBottom.resolved(scheme)),
            ("surface", surface),
        ]
        let foregrounds: [(String, ThemeColor)] = [
            ("ink", palette.ink),
            ("inkSecondary", palette.inkSecondary),
            ("inkTertiary", palette.inkTertiary),
        ]
        for (name, foreground) in foregrounds {
            for (backgroundName, background) in backgrounds {
                let ratio = foreground.resolved(scheme).contrastRatio(against: background)
                XCTAssertGreaterThanOrEqual(ratio, minimum,
                                            "\(scheme) \(name) on \(backgroundName): \(ratio)")
            }
        }

        let paired: [(String, ThemeColor, ThemeColor)] = [
            ("onPrimary/primaryStart", palette.onPrimary, palette.primaryStart),
            ("onPrimary/primaryEnd", palette.onPrimary, palette.primaryEnd),
            ("infoText/blueWash", palette.infoText, palette.blueWash),
            ("attention/attentionSurface", palette.attention, palette.attentionSurface),
            ("success/successSurface", palette.success, palette.successSurface),
            ("danger/dangerSurface", palette.danger, palette.dangerSurface),
        ]
        for (name, foreground, background) in paired {
            let ratio = foreground.resolved(scheme).contrastRatio(against: background.resolved(scheme))
            XCTAssertGreaterThanOrEqual(ratio, minimum, "\(scheme) \(name): \(ratio)")
        }
    }

    private func compositedSurface(for scheme: ColorScheme) -> RGBColor {
        let surface = AppTheme.Palette.surface.resolved(scheme)
        return surface.alpha < 1
            ? surface.blended(over: AppTheme.Palette.pageBottom.resolved(scheme))
            : surface
    }

    private func weight(of font: UIFont) -> CGFloat {
        let traits = font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        return (traits?[.weight] as? NSNumber)?.doubleValue ?? -1
    }
}
