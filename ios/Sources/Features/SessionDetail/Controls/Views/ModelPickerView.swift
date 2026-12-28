import SwiftUI

/// 底部的当前模型按钮：只负责「显示当前是什么 + 点开运行控制」。
struct ModelPickerView: View {

    /// 宿主算好的显示名（「模型名 · 等级名」）。
    let label: String
    /// 点一下做什么。打开哪个面由宿主决定。
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 4) {
                Image(systemName: "cpu")
                Text(label)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
            }
            .font(.footnote)
            .foregroundStyle(AppTheme.Palette.inkSecondary.color)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("模型：\(label)，打开运行控制")
    }
}
