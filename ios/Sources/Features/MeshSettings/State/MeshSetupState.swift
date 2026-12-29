/**
 * 组网录入那一段的状态：两份地址、接入密钥、能不能提交、保存并接入。
 *
 * 与 `PairingState` 分开：那一段换的是**身份**，这一段换的是**路径**，失败域也不同。
 * 三条纪律：构造不读盘；同一份 `config` 既落盘又交给连接域；`tailnetKey` 先捕获再清空。
 */
import Foundation
import Darwin

enum MeshEndpointProblem: Equatable {
    case hostEmpty
    case hostInvalid
    case portOutOfRange
}

@MainActor
@Observable
final class MeshSetupState {

    var controlURL: String
    var gatewayHost: String
    var gatewayPort: String
    /// 非 host / port 的 URL 部分（scheme、path、query、fragment）留在模板里，不展示也不丢。
    private var gatewayTemplate: URLComponents?
    /// 明文输入（用户要求：key 要看得见才敢确认贴对了）。提交时捕获并清空。
    var tailnetKey = ""

    /// 最近一次落盘的那一份。`retryMesh` 用它 —— 重试的是「存下来的配置」，不是草稿。
    private(set) var stored: MeshConfig
    /// 落盘。**注入**是为了让「存的那份与交出去的那份是同一份」能被断言 —— 真写 UserDefaults
    /// 时断言不了，而这条正是最容易写错的：分两次构造就会出现「存的是 A、连的是 B」。
    private let save: (MeshConfig) -> Void
    private let submit: (String, MeshConfig) async -> Void
    private let retry: (MeshConfig) async -> Void
    private let canReconnect: (MeshConfig) -> Bool

    init(stored: MeshConfig,
         save: @escaping (MeshConfig) -> Void = { $0.save() },
         submit: @escaping (String, MeshConfig) async -> Void,
         retry: @escaping (MeshConfig) async -> Void,
         canReconnect: @escaping (MeshConfig) -> Bool = { _ in false }) {
        self.stored = stored
        self.controlURL = stored.controlURLString
        let template = Self.template(of: stored)
        self.gatewayTemplate = template
        self.gatewayHost = template?.host ?? ""
        self.gatewayPort = template?.port.map(String.init) ?? ""
        self.save = save
        self.submit = submit
        self.retry = retry
        self.canReconnect = canReconnect
    }

    /// 把盘上读到的那份填进来。**读盘不在这里**：构造必须能重入，而 `@State` 的初值表达式
    /// 每次视图重建都求值一次 —— 构造里读盘会在那几次里各留一道痕迹。
    /// 无条件覆盖两格。前提是调用在用户能输入之前（这一屏刚建好时）：那一刻盘上那份永远是
    /// 最新的。从别处返回时重读会破这条前提，那时得改成「只在用户没动过时填」。
    func adoptStored(_ config: MeshConfig) {
        stored = config
        controlURL = config.controlURLString
        syncGatewayFields(from: config)
    }

    /// 读一次盘，把那两份地址填进草稿。读坏了不填 —— 提示由 `store.storedConfigDamaged` 给。
    /// **读盘归这一层**：视图层（含装配段）不碰持久化类型，它只决定「什么时候读」。
    func adoptStoredFromDisk(_ defaults: UserDefaults = .standard) {
        if case .ok(let config) = MeshConfig.read(defaults) { adoptStored(config) }
    }

    /// 现在这份输入构成的配置。**网关地址取归一后的形状**：盘上与连接域拿到的是
    /// 「实际会用的那个 URL」，而输入框里保留用户敲的主机 / 端口原文，直到保存那一刻才回填。
    var config: MeshConfig {
        let raw = gatewayDraftURLString
        let normalized = MeshConfig(controlURLString: controlURL, gatewayURLString: raw)
            .gatewayBaseURL?.absoluteString ?? raw
        return MeshConfig(controlURLString: controlURL, gatewayURLString: normalized)
    }

    private var trimmedHost: String {
        gatewayHost.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedPort: String {
        gatewayPort.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var gatewayScheme: String { gatewayTemplate?.scheme ?? "http" }

    /// 主机为空 / 格式不对 —— 视图按枚举给字段级说明，`State` 不放中文。
    var gatewayHostProblem: MeshEndpointProblem? {
        if trimmedHost.isEmpty { return .hostEmpty }
        return Self.isUsableGatewayHost(trimmedHost) ? nil : .hostInvalid
    }

    /// 端口留空是合法（交给 `gatewayBaseURL` 按 scheme 补默认）；非数字越界才是问题。
    var gatewayPortProblem: MeshEndpointProblem? {
        if trimmedPort.isEmpty { return nil }
        guard let port = Int(trimmedPort), (1...65535).contains(port) else { return .portOutOfRange }
        return nil
    }

    var isGatewayAddressUnusable: Bool {
        gatewayHostProblem != nil || gatewayPortProblem != nil
    }

    /// 是否和最近一次落盘的规范化 URL 不同。空白 / 默认端口补全不改变这个比较。
    var hasEndpointChange: Bool {
        config.gatewayBaseURL?.absoluteString != stored.gatewayBaseURL?.absoluteString
    }

    /// 控制面是否已偏离已存配置；控制面换家时旧节点身份不可复用。
    var hasControlPlaneChange: Bool {
        ControlPlaneRecord.normalize(config.controlURL) != ControlPlaneRecord.normalize(stored.controlURL)
    }

    /// 不改 key 也能保存：有节点可重连凭据、控制面未变、字段有效。
    private var canReuseExistingCredential: Bool {
        !hasControlPlaneChange && canReconnect(config)
    }

    /// 这次保存会让已有凭据重连（而不是只落盘，也不是新 key 重新接入）。
    var willReconnectWithExistingCredential: Bool {
        tailnetKey.isEmpty
            && gatewayHostProblem == nil
            && gatewayPortProblem == nil
            && config.isComplete
            && hasEndpointChange
            && canReuseExistingCredential
    }

    /// 可提交吗 —— 新 key 走首次接入；没有新 key 时只允许已有可重连凭据。
    var canSubmit: Bool {
        guard gatewayHostProblem == nil,
              gatewayPortProblem == nil,
              config.isComplete else { return false }
        return !tailnetKey.isEmpty || canReuseExistingCredential
    }

    /// 保存并接入：先落盘，再把**同一份**配置交给连接域。
    ///
    /// 不问「节点是不是正在起」：节点层会让在跑那次作废（代际），这里问一句只会让用户
    /// 白等一轮 —— 而用户点保存，正是想让在跑那次作废。
    func saveAndConnect() async {
        guard canSubmit else { return }
        let config = self.config
        let endpointChanged = hasEndpointChange
        let reuseCredential = canReuseExistingCredential
        let key = tailnetKey
        save(config)
        stored = config
        syncGatewayFields(from: config)
        tailnetKey = ""
        if !key.isEmpty {
            await submit(key, config)
        } else if endpointChanged && reuseCredential {
            await retry(config)
        }
        // else: 无新 key、无地址变化、有凭据时只保存；不拆旧连接。
    }

    /// 从归一后的 URL 回填字段与模板；path / query 等 URL 部分跟模板一起保留。
    private func syncGatewayFields(from config: MeshConfig) {
        let template = Self.template(of: config)
        gatewayTemplate = template
        gatewayHost = template?.host ?? ""
        gatewayPort = template?.port.map(String.init) ?? ""
    }

    private static func template(of config: MeshConfig) -> URLComponents? {
        guard let url = config.gatewayBaseURL else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)
    }

    /// 草稿拼成交给 `MeshConfig` 的原文；非法字段仍会拼一个形状，但 `canSubmit` 已被字段问题挡住。
    private var gatewayDraftURLString: String {
        var components = gatewayTemplate ?? URLComponents()
        components.scheme = gatewayScheme
        components.host = trimmedHost
        components.port = Int(trimmedPort)
        if let text = components.string { return text }
        return "\(gatewayScheme)://\(trimmedHost):\(trimmedPort)"
    }

    /// URLComponents.host 的 nil 判定拦不住转义 / 下划线 / 越界点分 IP，所以显式校验。
    private static func isUsableGatewayHost(_ host: String) -> Bool {
        if host.hasPrefix("[") || host.hasSuffix("]") {
            guard host.hasPrefix("["), host.hasSuffix("]") else { return false }
            let inner = String(host.dropFirst().dropLast())
            return !inner.isEmpty && Self.isIPv6(inner)
        }
        if host.contains(":") { return false }
        if host.allSatisfy({ $0 == "." || ("0"..."9").contains($0) }) {
            return Self.isIPv4(host)
        }
        guard host.count <= 253 else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        return labels.allSatisfy { label in
            guard (1...63).contains(label.count),
                  label.first != "-", label.last != "-" else { return false }
            return label.unicodeScalars.allSatisfy { allowed.contains($0) }
        }
    }

    private static func isIPv4(_ text: String) -> Bool {
        var address = in_addr()
        return text.withCString { inet_pton(AF_INET, $0, &address) == 1 }
    }

    private static func isIPv6(_ text: String) -> Bool {
        var address = in6_addr()
        return text.withCString { inet_pton(AF_INET6, $0, &address) == 1 }
    }

    /// 用存下来的那份配置重试 —— 用户没保存的新草稿不该被偷偷拿去连。
    func retryMesh() async {
        await retry(stored)
    }
}
