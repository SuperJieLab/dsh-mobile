import SwiftUI

/// 新建工作空间的目录浏览器：路径条、目录卡、固定底部主按钮。
/// 浏览 / 创建 / 成功 / 已存在 / 失败 / 截断全部读 `SessionListState` 的当前值，流程不搬。
struct WorkspaceBrowserView: View {
    let list: SessionListState
    let onClose: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if let listing = list.directoryListing {
                        pathBar(listing)
                        directoryCard(listing)
                        statusCard(listing)
                    } else if let failure = list.browseFailure {
                        notice(failure)
                    } else {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("正在读取 Mac 上的目录…")
                                .font(.footnote)
                                .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                        }
                        .padding(.vertical, 24)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            .background(AppBackground())
            .navigationTitle("新建工作空间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(hasOutcome ? "关闭" : "取消", action: onClose)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomAction
            }
        }
    }

    private var hasOutcome: Bool {
        WorkspaceBrowserText.hasOutcome(list.workspaceCreation)
    }

    private func pathBar(_ listing: DirectoryListing) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(listing.crumbs.enumerated()), id: \.element.path) { index, crumb in
                    Button {
                        browse(crumb.path)
                    } label: {
                        Text(crumb.name)
                            .font(.footnote.weight(crumb.path == listing.path ? .semibold : .regular))
                            .foregroundStyle(crumb.path == listing.path
                                             ? AppTheme.Palette.ink.color
                                             : AppTheme.Palette.infoText.color)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(crumb.path == listing.path)
                    .accessibilityLabel(crumb.path == listing.path
                                        ? "当前路径：\(crumb.path)"
                                        : "前往 \(crumb.path)")
                    if index < listing.crumbs.count - 1 {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppTheme.Palette.inkTertiary.color)
                    }
                }
            }
            .padding(.horizontal, 12)
        }
        .cardSurface(cornerRadius: AppTheme.Radius.control)
    }

    private func directoryCard(_ listing: DirectoryListing) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if listing.entries.isEmpty {
                Text("这一层没有子目录。")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            } else {
                ForEach(Array(listing.entries.enumerated()), id: \.element.path) { index, entry in
                    Button {
                        browse(entry.path)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: entry.hidden ? "folder.badge.questionmark" : "folder")
                                .foregroundStyle(AppTheme.Palette.infoText.color)
                            Text(entry.name)
                                .foregroundStyle(AppTheme.Palette.ink.color)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.Palette.inkTertiary.color)
                        }
                        .font(.subheadline)
                        .frame(minHeight: 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(CardPressButtonStyle())
                    .accessibilityLabel(entry.hidden ? "\(entry.name)，隐藏目录" : entry.name)

                    if index < listing.entries.count - 1 {
                        Rectangle()
                            .fill(AppTheme.Palette.contentBorder.color)
                            .frame(height: 1)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .cardSurface(cornerRadius: AppTheme.Radius.card)
    }

    private func statusCard(_ listing: DirectoryListing) -> some View {
        let status = WorkspaceBrowserText.status(
            creation: list.workspaceCreation,
            browseFailure: list.browseFailure,
            truncated: listing.truncated,
            path: listing.path
        )
        return Text(status.text)
            .font(.footnote)
            .foregroundStyle(status.isFailure
                             ? AppTheme.Palette.danger.color
                             : AppTheme.Palette.inkSecondary.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .cardSurface(cornerRadius: AppTheme.Radius.card)
    }

    private func notice(_ failure: String) -> some View {
        Text(failure)
            .font(.footnote)
            .foregroundStyle(AppTheme.Palette.danger.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .cardSurface(cornerRadius: AppTheme.Radius.card)
    }

    private var bottomAction: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(AppTheme.Palette.contentBorder.color)
                .frame(height: 1)
            Button {
                if hasOutcome {
                    onClose()
                } else {
                    submitCurrentDirectory()
                }
            } label: {
                HStack(spacing: 8) {
                    if list.isCreatingWorkspace {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(hasOutcome
                         ? "完成"
                         : list.isCreatingWorkspace ? "正在创建…" : "在这里新建")
                }
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(!hasOutcome && (list.directoryListing == nil || list.isCreatingWorkspace))
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .background(reduceTransparency
                    ? AppTheme.Palette.surfaceOpaque.color
                    : AppTheme.Palette.surface.color)
    }

    private func browse(_ path: String) {
        Task { await list.browseDirectory(path) }
    }

    private func submitCurrentDirectory() {
        guard let path = list.directoryListing?.path else { return }
        Task { await list.createWorkspace(path: path) }
    }
}
