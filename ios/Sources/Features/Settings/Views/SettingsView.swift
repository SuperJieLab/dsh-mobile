import SwiftUI

/// 设置：先给接入一个只读摘要，再按问题进入组网、配对；诊断与操作历史退到折叠里。
/// 配置动作仍只在既有路由里，摘要不推断比 `meshSummary` / `isPaired` 更强的事实。
struct SettingsView: View {
    let state: SettingsState

    @State private var exported: ExportedBundle?
    @State private var diagnosticsExpanded = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let summary = SettingsAccessSummary.make(meshSummary: state.meshSummary,
                                                 isPaired: state.isPaired)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                summaryCard(summary)
                accessLinks
                Text("组网负责找到 Mac；配对让这台 iPhone 可以访问它。")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                    .padding(.horizontal, 2)
                diagnosticsSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(AppBackground())
        .navigationTitle("设置")
        .sheet(item: $exported) { item in
            ShareSheet(items: [item.url])
        }
    }

    private func summaryCard(_ summary: SettingsAccessSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(summary.headline)
                .appFont(AppTheme.Typography.title)
                .foregroundStyle(AppTheme.Palette.ink.color)
            summaryLine("组网", summary.meshLine)
            summaryLine("配对", summary.pairingLine)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .cardSurface(cornerRadius: AppTheme.Radius.card)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(summary.accessibilityLabel)
    }

    private func summaryLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .foregroundStyle(AppTheme.Palette.inkSecondary.color)
            Spacer(minLength: 12)
            Text(value)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(AppTheme.Palette.ink.color)
        }
        .font(.subheadline)
    }

    private var accessLinks: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("接入路径")
                .appFont(AppTheme.Typography.title)
                .foregroundStyle(AppTheme.Palette.ink.color)
            VStack(spacing: 0) {
                NavigationLink(value: Destination.mesh) {
                    linkRow(icon: "network", title: "组网", value: state.meshSummary)
                }
                .buttonStyle(CardPressButtonStyle())
                Rectangle()
                    .fill(AppTheme.Palette.contentBorder.color)
                    .frame(height: 1)
                NavigationLink(value: Destination.pairing) {
                    linkRow(icon: "link", title: "配对",
                            value: state.isPaired ? "已配对" : "未配对")
                }
                .buttonStyle(CardPressButtonStyle())
            }
            .padding(.horizontal, 16)
            .cardSurface(cornerRadius: AppTheme.Radius.card)
        }
    }

    private func linkRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(AppTheme.Palette.infoText.color)
            Text(title)
                .foregroundStyle(AppTheme.Palette.ink.color)
            Spacer(minLength: 8)
            Text(value)
                .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                .multilineTextAlignment(.trailing)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.Palette.inkTertiary.color)
        }
        .font(.subheadline)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    private var diagnosticsSection: some View {
        VStack(spacing: 0) {
            Button {
                if reduceMotion {
                    diagnosticsExpanded.toggle()
                } else {
                    withAnimation(.snappy) { diagnosticsExpanded.toggle() }
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "stethoscope")
                        .foregroundStyle(AppTheme.Palette.infoText.color)
                    Text("诊断与操作历史")
                        .foregroundStyle(AppTheme.Palette.ink.color)
                    Spacer(minLength: 8)
                    Image(systemName: diagnosticsExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.Palette.inkTertiary.color)
                }
                .font(.subheadline)
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("诊断与操作历史")
            .accessibilityValue(diagnosticsExpanded ? "已展开" : "已折叠")

            if diagnosticsExpanded {
                Rectangle()
                    .fill(AppTheme.Palette.contentBorder.color)
                    .frame(height: 1)
                Button {
                    exported = state.prepareDiagnostics().map(ExportedBundle.init(url:))
                } label: {
                    HStack {
                        Text("导出诊断包")
                        Spacer(minLength: 8)
                    }
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.Palette.ink.color)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Rectangle()
                    .fill(AppTheme.Palette.contentBorder.color)
                    .frame(height: 1)
                NavigationLink(value: Destination.audit) {
                    HStack {
                        Text("操作历史")
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.Palette.inkTertiary.color)
                    }
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.Palette.ink.color)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(CardPressButtonStyle())
                Text("诊断包带走过程（日志、崩溃、性能），可发给别人看；操作历史只列谁改了什么。")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                    .padding(.vertical, 8)
            }
        }
        .padding(.horizontal, 16)
        .cardSurface(cornerRadius: AppTheme.Radius.card)
    }
}
