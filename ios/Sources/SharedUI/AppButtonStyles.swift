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

/// A colourless press response for cards and rows that are `NavigationLink` labels.
struct CardPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CardPressBody(configuration: configuration)
    }
}

private struct CardPressBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .opacity(ActionFeedback.opacity(isPressed: configuration.isPressed, isEnabled: isEnabled))
            .scaleEffect(ActionFeedback.scale(isPressed: configuration.isPressed, reduceMotion: reduceMotion))
            .animation(reduceMotion ? nil : AppTheme.Motion.press, value: configuration.isPressed)
    }
}

enum ActionFeedback {
    static func opacity(isPressed: Bool, isEnabled: Bool) -> Double {
        guard isEnabled else { return 0.45 }
        return isPressed ? 0.92 : 1
    }

    static func scale(isPressed: Bool, reduceMotion: Bool) -> CGFloat {
        isPressed && !reduceMotion ? 0.98 : 1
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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        configuration.label
            .appFont(AppTheme.Typography.action)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 16)
            .background(background)
            .opacity(ActionFeedback.opacity(isPressed: configuration.isPressed, isEnabled: isEnabled))
            .scaleEffect(ActionFeedback.scale(isPressed: configuration.isPressed, reduceMotion: reduceMotion))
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
                .fill(reduceTransparency
                      ? AppTheme.Palette.surfaceOpaque.color
                      : AppTheme.Palette.surface.color)
                .overlay(shape.strokeBorder(AppTheme.Palette.contentBorder.color, lineWidth: 1))
        }
    }
}
