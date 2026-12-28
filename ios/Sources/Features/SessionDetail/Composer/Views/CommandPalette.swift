import SwiftUI

/// 命令候选面板：输入框上方的一块列表。
/// 它只在「草稿正在敲命令」时出现（判定在 `SlashTrigger`），点一条就回填草稿 ——
/// 三面与目录同构：等待 / 有内容（含「一条都没有」与「没有匹配」两种）/ 失败 + 重试。
struct CommandPalette: View {

    /// 目录的三面。取数与判定都在里面，这里只读。
    let directory: CommandDirectory
    /// 过滤用的查询串（`SlashTrigger.querying` 里那一段）。
    let query: String
    /// 选中一条：把回填好的草稿交出去。
    let onPick: (CommandDescriptor) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 面板高度上限：给输入框与消息流都留位置，别让候选把整屏占满。
    private static let maxHeight: CGFloat = 220

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(maxHeight: Self.maxHeight, alignment: .top)
        .cardSurface(cornerRadius: AppTheme.Radius.control)
        .padding(.horizontal, 4)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var content: some View {
        switch directory.outcome {
        case .waiting:
            ProgressView()
                .controlSize(.small)
                .padding(8)

        case .failed(let cause):
            VStack(alignment: .leading, spacing: 4) {
                Text(cause.line)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("重试") { Task { await directory.reload() } }
                    .font(.caption)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .padding(8)

        case .ready(let commands):
            if commands.isEmpty {
                Text(CommandDirectory.emptyNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(8)
            } else {
                let matches = CommandDirectory.match(commands, query: query)
                if matches.isEmpty {
                    Text(CommandDirectory.noMatchNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(8)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(matches, id: \.name) { command in
                                row(command)
                            }
                        }
                    }
                }
            }
        }
    }

    /// 一行候选：名字（等宽，与命令行的观感一致）+ 参数占位 + 一句说明。
    ///
    /// 参数占位来自宿主的 `input.hint`（拼法在 `CommandText.swift` 的 `invocation`）——
    /// 用户选了带参数的命令之后，才知道后面该写什么。
    private func row(_ command: CommandDescriptor) -> some View {
        Button {
            onPick(command)
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(command.invocation)
                    .font(.footnote)
                    .monospaced()
                if !command.description.isEmpty {
                    Text(command.description)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
