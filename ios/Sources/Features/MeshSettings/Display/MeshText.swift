/**
 * 组网状态的句子 —— 设置页的副标题读它。
 *
 * 住 `Display/`：`State/` 不放用户可见的中文，「未配置」是产品决定。
 */
import Foundation

/// 组网阶段的一句话。
func meshPhaseText(_ phase: MeshPhase) -> String {
    switch phase {
    case .needsSetup: "未配置"
    case .connecting: "连接中…"
    case .ready: "已入虚拟网"
    case .failed(.badKey): "密钥无效"
    case .failed(.needsAuthKey): "需要重新接入"
    case .failed(.pendingApproval): "等待批准"
    case .failed(.unreachable): "组网服务不可达"
    }
}

/// 隧道产物在不在 —— 诊断包读它。
///
/// 单列的理由：阶段说「已入虚拟网」与「此刻发得出去」不是一回事。对外重连只认后者，
/// 排障时先看这一行比从日志尾巴里倒推快得多。
func tunnelProductText(_ hasRoute: Bool) -> String {
    hasRoute ? "隧道产物：有" : "隧道产物：无"
}

/// 节点五态的一句话 —— 连接详情页读它。
///
/// 与 `meshPhaseText` 是两种事实（网关通不通 / 节点起没起来），所以 `.registering` 不写
/// 「连接中…」；两个函数仍住一处，免得这些词长出第二份。
func nodeStateText(_ state: TailnetNodeState) -> String {
    switch state {
    case .noIdentity: "未配置"
    case .registering: "注册中"
    case .running: "已入虚拟网"
    case .failed(.badKey): "密钥无效或过期"
    case .failed(.needsAuthKey): "需要重新接入密钥"
    case .failed(.pendingApproval): "等待管理员批准设备"
    case .failed(.unreachable): "组网服务不可达"
    }
}

/// 网关对端两个字段的错误提示。State 只吐枚举，文案住这里。
func meshEndpointProblemText(_ problem: MeshEndpointProblem) -> String {
    switch problem {
    case .hostEmpty: "请填对端 IP 或主机"
    case .hostInvalid: "主机格式不对，只填 IP 或主机名"
    case .portOutOfRange: "端口要在 1–65535 之间"
    }
}
