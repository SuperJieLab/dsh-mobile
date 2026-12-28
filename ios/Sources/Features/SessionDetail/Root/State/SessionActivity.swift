import Foundation

/// 会话顶部那句「在等什么 / 在跑什么」的纯派生。
/// 等待压过运行；没有活动时顶部让 `sync.status.line` 说话。
enum SessionActivity: Equatable {
    case awaitingApproval
    case awaitingQuestion
    case running
    case idle

    var isWaiting: Bool {
        self == .awaitingApproval || self == .awaitingQuestion
    }

    static func make(approvals: Int,
                     questions: Int,
                     hasRunningActivity: Bool) -> SessionActivity {
        if approvals > 0 { return .awaitingApproval }
        if questions > 0 { return .awaitingQuestion }
        if hasRunningActivity { return .running }
        return .idle
    }

    /// 运行证据必须读 `sync.snapshot.nodes` 的全部节点：`sync.nodes` 只有可见节点，
    /// 而还没出正文的 assistant 或已定稿 assistant 后面的 running 工具都可能是 hidden。
    static func hasRunningActivity(in nodes: [ChatNode]) -> Bool {
        for node in nodes {
            switch node.data {
            case .assistant(let assistant) where assistant.status == .running:
                return true
            case .process(let process):
                let hasRunningTool = process.segment.entries.contains { entry in
                    guard case .tool(let tool) = entry else { return false }
                    return tool.status == .running
                }
                if hasRunningTool { return true }
            default:
                continue
            }
        }
        return false
    }
}
