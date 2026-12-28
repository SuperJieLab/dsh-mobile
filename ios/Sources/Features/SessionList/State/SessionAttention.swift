/**
 * 首屏「等你处理」的纯派生摘要：把两个 App 级待处理表的当前条目，加上当前会话标题，
 * 变成视图可逐条渲染的值。
 *
 * 这里不存条目、不持有 store、不写字面文案：同一输入必得同一顺序；真正的唯一来源仍是
 * `ApprovalStore` 与 `QuestionStore`。`sessionTitle` 可以缺 —— 标题回退归 Display。
 */
import Foundation

struct SessionAttentionItem: Identifiable, Equatable {
    enum Kind: Equatable {
        case approval(toolName: String, reason: String?)
        case question(count: Int)
    }

    /// 前缀避免两张表的 eventId 同名时在 `ForEach` 里成为同一身份。
    let id: String
    let sessionId: String
    /// 当前列表行上的标题；未知或本来无标题时为 nil。
    let sessionTitle: String?
    let kind: Kind
}

struct SessionAttentionSummary: Equatable {
    let items: [SessionAttentionItem]

    var count: Int { items.count }
    var isEmpty: Bool { items.isEmpty }

    /// 审批先、提问后，各自保持到达顺序；全部当前待处理项都保留，不按列表可见性过滤。
    static func make(approvals: [ApprovalTable.Entry],
                     questions: [QuestionTable.Entry],
                     rows: [SessionRow]) -> SessionAttentionSummary {
        var titles: [String: String] = [:]
        for row in rows {
            if let title = row.title {
                titles[row.id] = title
            }
        }

        let approvalItems = approvals.map { entry in
            SessionAttentionItem(
                id: "approval:\(entry.eventId)",
                sessionId: entry.sessionId,
                sessionTitle: titles[entry.sessionId],
                kind: .approval(toolName: entry.toolName, reason: entry.reason)
            )
        }
        let questionItems = questions.map { entry in
            SessionAttentionItem(
                id: "question:\(entry.eventId)",
                sessionId: entry.sessionId,
                sessionTitle: titles[entry.sessionId],
                kind: .question(count: entry.visibleQuestions.count)
            )
        }
        return SessionAttentionSummary(items: approvalItems + questionItems)
    }
}
