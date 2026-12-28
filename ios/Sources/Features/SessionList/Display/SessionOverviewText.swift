/**
 * User-facing copy for the session overview. The state layer only supplies values and kinds;
 * all fallbacks, labels, actions and the summary line live here so they can be tested without
 * constructing the view.
 */
import Foundation

enum SessionOverviewText {
    static let waitingTitle = "等你处理"
    static let workspaceTitle = "工作空间"
    static let newWorkspaceAction = "＋ 工作空间"
    static let newWorkspaceAccessibility = "新建工作空间"
    static let emptyTitle = "还没有工作空间"
    static let emptyDetail = "在 Mac 上选一个目录。工作空间就建在那个目录里。"

    /// N running, M waiting. Zero parts disappear; both zero removes the line.
    static func summary(running: Int, pending: Int) -> String? {
        var parts: [String] = []
        if running > 0 { parts.append("\(running) 个进行中") }
        if pending > 0 { parts.append("\(pending) 项待处理") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func title(for item: SessionAttentionItem) -> String {
        item.sessionTitle ?? "（无标题）"
    }

    static func status(for kind: SessionAttentionItem.Kind) -> String {
        switch kind {
        case .approval: "待批准"
        case .question: "待回答"
        }
    }

    static func detail(for kind: SessionAttentionItem.Kind) -> String {
        switch kind {
        case .approval(let toolName, let reason):
            let tool = toolName.isEmpty ? "工具" : toolName
            guard let reason, !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return "\(tool) 请求批准"
            }
            return "\(tool) · \(reason)"
        case .question(let count):
            return "\(count) 个问题"
        }
    }

    static func action(for kind: SessionAttentionItem.Kind) -> String {
        switch kind {
        case .approval: "查看请求"
        case .question: "去回答"
        }
    }
}
