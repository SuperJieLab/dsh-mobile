/**
 * Shared surfaces for the C interface direction.
 *
 * Content surfaces stay opaque enough to read over the page gradient. A floating surface has
 * to come through this file's glass entry so the material budget remains inspectable. These
 * modifiers are presentation-only; they never read feature state or change layout ownership.
 */
import SwiftUI

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [AppTheme.Palette.pageTop.color, AppTheme.Palette.pageBottom.color],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [
                    AppTheme.Palette.primaryStart.color.opacity(0.12),
                    AppTheme.Palette.primaryStart.color.opacity(0),
                ],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 360
            )
        }
        .ignoresSafeArea()
    }
}

struct CardSurface: ViewModifier {
    var cornerRadius: CGFloat = AppTheme.Radius.card
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let fill = reduceTransparency
            ? AppTheme.Palette.surfaceOpaque.color
            : AppTheme.Palette.surface.color
        content
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(AppTheme.Palette.contentBorder.color, lineWidth: 1))
            .shadow(color: AppTheme.Palette.shadow.color, radius: 18, x: 0, y: 10)
    }
}

struct GlassSurface: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if reduceTransparency {
            content
                .background(AppTheme.Palette.surfaceOpaque.color, in: shape)
                .overlay(shape.strokeBorder(AppTheme.Palette.contentBorder.color, lineWidth: 1))
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            content.background(.bar, in: .rect(cornerRadius: cornerRadius))
        }
    }
}

extension View {
    func cardSurface(cornerRadius: CGFloat = AppTheme.Radius.card) -> some View {
        modifier(CardSurface(cornerRadius: cornerRadius))
    }

    func glassSurface(cornerRadius: CGFloat = AppTheme.Radius.composer) -> some View {
        modifier(GlassSurface(cornerRadius: cornerRadius))
    }
}
