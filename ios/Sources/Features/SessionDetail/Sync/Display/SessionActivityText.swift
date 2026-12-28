import Foundation

/// 会话顶部状态行的说法。状态 / 连接的值来自状态层，中文只在这里落成句子。
enum SessionActivityText {
    static func status(for activity: SessionActivity) -> String? {
        switch activity {
        case .awaitingApproval: "等待你批准"
        case .awaitingQuestion: "等待你回答"
        case .running: "DSH 正在运行"
        case .idle: nil
        }
    }

    static func waitingDetail(for activity: SessionActivity) -> String? {
        switch activity {
        case .awaitingApproval: "这次操作需要授权"
        case .awaitingQuestion: "DSH 有问题要问你"
        case .running, .idle: nil
        }
    }

    /// 空闲时让原来底部/页脚的状态句来当主句；运行 / 等待时优先说活动。
    static func primary(activity: SessionActivity, syncStatus: SessionStatus.Value) -> String {
        status(for: activity) ?? syncStatus.line
    }

    /// 有运行或等待时，同步失败仍须占一行 —— 别被活动句藏在后面。
    static func failure(activity: SessionActivity,
                        syncStatus: SessionStatus.Value) -> String? {
        guard activity != .idle, case .failed = syncStatus else { return nil }
        return syncStatus.line
    }

    static func context(usage: UsagePayload?) -> String {
        "上下文 \(usage?.percentText ?? "--")"
    }
}

/// 顶部只画需要看一眼的连接异常（中继 or 断线 / 组网未就绪），正常直连没有这一条。
struct SessionConnectionPrompt: Equatable {
    enum Tone: Equatable {
        case info
        case danger
    }

    let text: String
    let systemImage: String
    let tone: Tone

    static func make(phase: ConnectionPhase,
                     mesh: MeshPhase?,
                     carrier: CarrierPath?) -> SessionConnectionPrompt? {
        let cell = ComposerStripModel.network(phase: phase, mesh: mesh, carrier: carrier)
        switch phase {
        case .idle, .connecting:
            return nil
        case .ready:
            guard carrier == .relay else { return nil }
            return SessionConnectionPrompt(text: cell.text, systemImage: cell.systemImage, tone: .info)
        case .waiting:
            return SessionConnectionPrompt(text: cell.text, systemImage: cell.systemImage, tone: .danger)
        case .awaitingMesh:
            switch mesh {
            case .connecting, .ready:
                return nil
            case .needsSetup, .failed, nil:
                return SessionConnectionPrompt(text: cell.text,
                                               systemImage: cell.systemImage,
                                               tone: .danger)
            }
        }
    }
}
