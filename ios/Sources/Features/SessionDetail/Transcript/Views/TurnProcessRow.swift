import SwiftUI

/// 一轮的过程：折叠头（一行摘要）+ 展开后的过程行。
///
/// 默认收起 —— 一轮里二十次工具调用、几千字思考，铺开会把对话本身淹掉。最终答案**不在**折叠里
/// （组装器已划成独立节点），故收起后读起来是「你说什么 → 它做了什么 → 它答什么」。
struct TurnProcessRow: View {

    let segment: ProcessSegment
    @Environment(\.markdownCache) private var cache

    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if segment.hasHeader, let summary = ProcessText.summary(segment.entries) {
                header(summary)
                if expanded { entries }
            } else {
                // 没有折叠头就收起不了 ——
                // 窗口切半的那一组（`turn/start` 不在窗口里）仍如实平铺。
                entries
            }
        }
        .padding(.vertical, 2)
    }

    private func header(_ summary: String) -> some View {
        Button {
            expanded.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .font(.caption2)
                Text(summary)
                    .font(.footnote)
                Spacer(minLength: 0)
            }
            .foregroundStyle(AppTheme.Palette.inkSecondary.color)
            .contentShape(.rect)
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    private var entries: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 身份取事件 seq（`ProcessEntry.id`），不取偏移 —— 往回翻插行会让偏移挪位、
            // 展开行自己收回去。
            ForEach(segment.entries) { entry in
                switch entry {
                case .thinking(_, _, _, let text, _):
                    ThinkingRow(text: text)
                case .tool(let row):
                    ToolRowView(row: row)
                case .text(_, _, _, let text, _):
                    // 一轮中间的助手文本（不是最终答案的那部分）—— 它也是「说过的话」，按正文
                    // 排版、不缩成一行摘要。与最终答案同为 markdown 源文，故走同一套解析与渲染。
                    // 选择与行宽都不在这里挂：整屏一处选择、宽度交给 List 的行容器 ——
                    // 展开后一屏几十条，逐条挂就是逐条解一次父宽。
                    MarkdownText(source: text, cache: cache)
                        .font(.callout)
                }
            }
        }
        .padding(.leading, 6)
    }
}

/// 一段思考。默认只露一行——思考常常长过整轮的工具调用，全文铺开会把过程冲掉。
private struct ThinkingRow: View {

    let text: String

    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("思考")
                .font(.caption2)
                .foregroundStyle(AppTheme.Palette.inkTertiary.color)
            Text(text)
                .font(.footnote)
                .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                .lineLimit(expanded ? nil : 3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 44, alignment: .leading)
        .contentShape(.rect)
        .onTapGesture { expanded.toggle() }
    }
}
