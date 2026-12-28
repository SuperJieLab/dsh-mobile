/**
 * The shared action styles for the C interface direction: one filled primary action and one
 * quiet secondary action, both keeping the 44pt touch floor and the app's scaled type role.
 *
 * The style only decorates its label. It never performs the action, checks product state, or
 * replaces a view's disabled/confirmation path.
 */
import SwiftUI

struct PrimaryActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ActionButtonBody(configuration: configuration, kind: .primary)
    }
}

struct SecondaryActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ActionButtonBody(configuration: configuration, kind: .secondary)
    }
}

private enum ActionButtonKind {
    case primary
    case secondary
}

private struct ActionButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: ActionButtonKind

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .appFont(AppTheme.Typography.action)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 16)
            .background(background)
            .opacity(isEnabled ? (configuration.isPressed ? 0.92 : 1) : 0.45)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : AppTheme.Motion.press, value: configuration.isPressed)
    }

    private var foreground: Color {
        switch kind {
        case .primary: AppTheme.Palette.onPrimary.color
        case .secondary: AppTheme.Palette.ink.color
        }
    }

    @ViewBuilder
    private var background: some View {
        let shape = RoundedRectangle(cornerRadius: AppTheme.Radius.control, style: .continuous)
        switch kind {
        case .primary:
            shape
                .fill(AppTheme.primaryFill)
                .shadow(color: AppTheme.Palette.shadow.color, radius: 14, x: 0, y: 8)
        case .secondary:
            shape
                .fill(AppTheme.Palette.surface.color)
                .overlay(shape.strokeBorder(AppTheme.Palette.contentBorder.color, lineWidth: 1))
        }
    }
}
