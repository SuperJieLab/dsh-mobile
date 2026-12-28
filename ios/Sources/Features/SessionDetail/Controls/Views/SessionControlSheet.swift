import SwiftUI

/// 一张「运行控制」半屏：模型与推理、权限、上下文占用都在这里。
/// 只读各自的 state，动作仍回各自的写路径 —— 不合并事实源，也不假装它们同生共死。
struct SessionControlSheet: View {
    let catalog: ModelCatalogState
    let permission: PermissionState
    let usage: UsagePayload?
    let selected: ModelSelection?
    let syncStatus: SessionStatus.Value
    let onSelect: (ModelSelection) -> Void
    let onClose: () -> Void

    @State private var path: [Page] = []
    @State private var confirming: PermissionState.Choice?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("作用于当前会话 · 只改变后续请求")
                        .font(.footnote)
                        .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                    modelSection
                    if permission.showsCell {
                        permissionSection
                    }
                    usageSection
                }
                .padding(20)
            }
            .background(AppBackground())
            .navigationTitle("运行控制")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", action: onClose)
                }
            }
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .models:
                    modelPage
                }
            }
        }
        .presentationDetents([.medium, .large])
        .alert(confirming?.confirmation?.title ?? "",
               isPresented: isConfirming,
               presenting: confirming) { choice in
            Button(choice.confirmation?.confirm ?? "") {
                Task { await permission.choose(choice.value) }
            }
            Button(PermissionState.Choice.cancel, role: .cancel) { confirming = nil }
        } message: { choice in
            Text(choice.confirmation?.message ?? "")
        }
    }

    // MARK: - 模型与推理

    private var modelSection: some View {
        section("模型与推理") {
            switch catalog.outcome {
            case .waiting:
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在加载模型目录…")
                        .font(.footnote)
                        .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                }

            case .failed(let cause):
                Text(cause.line)
                    .font(.footnote)
                    .foregroundStyle(AppTheme.Palette.danger.color)
                Button("重试") { Task { await catalog.reload() } }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())

            case .ready:
                NavigationLink(value: Page.models) {
                    HStack(spacing: 8) {
                        Image(systemName: "cpu")
                        Text(currentModelName)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.Palette.ink.color)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if let menu = catalog.menu(selected: selected) {
                    if menu.levels.isEmpty {
                        Text("这个模型没有可调的推理等级")
                            .font(.footnote)
                            .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                    } else {
                        HStack(spacing: 8) {
                            Text("推理等级")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.Palette.ink.color)
                            Spacer(minLength: 8)
                            Picker("推理等级", selection: levelBinding(menu)) {
                                ForEach(menu.levels) { level in
                                    Text(level.label.text).tag(level.id)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .tint(AppTheme.Palette.infoText.color)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                            .disabled(menu.selectedLevelID == nil)
                        }
                    }
                }
            }

            if case .failed(.selecting, _) = syncStatus {
                Text(syncStatus.line)
                    .font(.footnote)
                    .foregroundStyle(AppTheme.Palette.danger.color)
            }
        }
    }

    private var currentModelName: String {
        let shown = selected ?? catalog.lastKnownDefault
        return shown.flatMap { catalog.displayName(for: $0.model) } ?? modelDisplayName(shown)
    }

    private func levelBinding(_ menu: ModelMenu) -> Binding<String> {
        Binding(
            get: { menu.selectedLevelID ?? "" },
            set: { id in
                guard let level = menu.levels.first(where: { $0.id == id }) else { return }
                onSelect(level.selection)
            }
        )
    }

    private var modelPage: some View {
        Group {
            switch catalog.outcome {
            case .waiting:
                ProgressView("正在加载模型…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

            case .failed(let cause):
                VStack(spacing: 12) {
                    Text(cause.line)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("重试") { Task { await catalog.reload() } }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            case .ready:
                modelList
            }
        }
        .navigationTitle("模型")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var modelList: some View {
        List {
            if let menu = catalog.menu(selected: selected) {
                if menu.isEmpty {
                    Text(ModelCatalog.emptyNote)
                        .foregroundStyle(.secondary)
                }
                ForEach(menu.groups) { group in
                    Section(group.name) {
                        ForEach(group.choices) { choice in
                            Button {
                                onSelect(choice.selection)
                                if !path.isEmpty { path.removeLast() }
                            } label: {
                                HStack {
                                    Text(choice.label)
                                    Spacer()
                                    if choice.isSelected {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(AppTheme.Palette.infoText.color)
                                    }
                                }
                                .contentShape(Rectangle())
                                .frame(minHeight: 44)
                            }
                        }
                    }
                }
                if !menu.failures.isEmpty {
                    Section("暂时不可用") {
                        ForEach(menu.failures, id: \.id) { failure in
                            Text("\(failure.name)（\(failure.message)）")
                                .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                        }
                        Button("重试") { Task { await catalog.reload() } }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
    }

    // MARK: - 权限

    private var permissionSection: some View {
        section("权限") {
            HStack {
                Text("当前")
                Spacer()
                Text(permission.currentLabel?.text ?? PermissionState.unknownLabel)
                    .foregroundStyle(AppTheme.Palette.ink.color)
            }
            .font(.subheadline)

            permissionStatusRows
            permissionChoiceRows
            permissionRetry
        }
    }

    @ViewBuilder
    private var permissionStatusRows: some View {
        if let line = permission.outcomeLine {
            Text(line)
                .font(.footnote)
                .foregroundStyle(permissionOutcomeTint)
        }
        if let failure = permission.failureLine {
            Text(failure)
                .font(.footnote)
                .foregroundStyle(AppTheme.Palette.danger.color)
        }
    }

    @ViewBuilder
    private var permissionChoiceRows: some View {
        ForEach(permission.choices) { choice in
            Button {
                pick(choice)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: choice.isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(choice.isSelected
                                         ? AppTheme.Palette.infoText.color
                                         : AppTheme.Palette.inkTertiary.color)
                    Text(choice.label.text)
                    Spacer(minLength: 0)
                }
                .font(.subheadline)
                .contentShape(Rectangle())
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }

        if permission.choices.contains(where: { $0.needsConfirmation }) {
            Text("切到「完全权限」或「自动审查」时会再次确认。")
                .font(.footnote)
                .foregroundStyle(AppTheme.Palette.inkSecondary.color)
        }
    }

    @ViewBuilder
    private var permissionRetry: some View {
        if case .failed = permission.outcome {
            Button("重试") { Task { await permission.reload() } }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
    }

    private var permissionOutcomeTint: Color {
        if case .failed = permission.outcome { return AppTheme.Palette.danger.color }
        return AppTheme.Palette.inkSecondary.color
    }

    private func pick(_ choice: PermissionState.Choice) {
        if choice.needsConfirmation {
            confirming = choice
        } else {
            Task { await permission.choose(choice.value) }
        }
    }

    private var isConfirming: Binding<Bool> {
        Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } })
    }

    // MARK: - 上下文

    private var usageSection: some View {
        section("上下文占用") {
            if let usage {
                VStack(alignment: .leading, spacing: 4) {
                    Text(usage.percentText)
                        .font(.largeTitle.monospacedDigit().weight(.semibold))
                        .foregroundStyle(AppTheme.Palette.ink.color)
                    Text(usage.figures)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                }

                if let breakdown = usage.breakdown {
                    shareBar(breakdown)
                    VStack(alignment: .leading, spacing: 8) {
                        tokenRow("系统提示词", breakdown.systemTokens)
                        tokenRow("工具定义", breakdown.toolsTokens)
                        tokenRow("对话消息", breakdown.messageTokens)
                    }
                }
            } else {
                Text("没有读数")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.Palette.ink.color)
                Text("这一处还没有上下文占用数据 —— 等 DSH 再跑一轮就会出现。")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.Palette.inkSecondary.color)
            }
        }
    }

    private func shareBar(_ breakdown: UsageBreakdown) -> some View {
        let parts: [(tokens: Int, color: Color)] = [
            (breakdown.systemTokens, AppTheme.Palette.infoText.color),
            (breakdown.toolsTokens, AppTheme.Palette.success.color),
            (breakdown.messageTokens, AppTheme.Palette.inkTertiary.color),
        ]
        let total = max(1, parts.reduce(0) { $0 + $1.tokens })
        return GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(0..<parts.count, id: \.self) { index in
                    Rectangle()
                        .fill(parts[index].color)
                        .frame(width: proxy.size.width * CGFloat(parts[index].tokens) / CGFloat(total))
                }
            }
        }
        .frame(height: 8)
        .clipShape(.rect(cornerRadius: 4))
        .accessibilityHidden(true)
    }

    private func tokenRow(_ label: String, _ tokens: Int) -> some View {
        HStack {
            Text(label)
            Spacer(minLength: 8)
            Text("~\(formatTokens(tokens))")
                .monospacedDigit()
                .foregroundStyle(AppTheme.Palette.inkSecondary.color)
        }
        .font(.footnote)
    }

    // MARK: - scaffolding

    private func section<Content: View>(_ title: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .appFont(AppTheme.Typography.title)
                .foregroundStyle(AppTheme.Palette.ink.color)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .cardSurface(cornerRadius: AppTheme.Radius.card)
    }

    private enum Page: Hashable {
        case models
    }
}
