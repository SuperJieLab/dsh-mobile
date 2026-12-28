/**
 * Compact status labels used inside decision cards. The tone selects a semantic foreground
 * and surface pair; the caller chooses the tone, this view never infers one from business state.
 */
import SwiftUI

enum StatusTone: Equatable {
    case attention
    case info

    var foreground: Color {
        switch self {
        case .attention: AppTheme.Palette.attention.color
        case .info: AppTheme.Palette.infoText.color
        }
    }

    var surface: Color {
        switch self {
        case .attention: AppTheme.Palette.attentionSurface.color
        case .info: AppTheme.Palette.blueWash.color
        }
    }
}

struct StatusCapsule: View {
    let title: String
    let systemImage: String?
    let tone: StatusTone

    init(_ title: String, systemImage: String? = nil, tone: StatusTone) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
    }

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .accessibilityHidden(true)
            }
            Text(title)
                .appFont(AppTheme.Typography.label)
        }
        .foregroundStyle(tone.foreground)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tone.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(tone.foreground.opacity(0.18), lineWidth: 0.5))
    }
}
