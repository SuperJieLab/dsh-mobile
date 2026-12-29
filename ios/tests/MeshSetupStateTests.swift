/**
 * 组网录入那一段的不变式 —— 都对着一段具体的坑，不是覆盖率。
 *
 * 判定都由「替身收下什么」来判：保存与提交各是一个闭包，于是「存的是不是交出去的那份」
 * 可以直接比对，不必去读 UserDefaults（读了也说不清是不是这一次写的）。
 */
import Foundation
import XCTest

@testable import DshMobile

@MainActor
final class MeshSetupStateTests: XCTestCase {

    private func state(
        stored: MeshConfig = MeshConfig(controlURLString: "", gatewayURLString: ""),
        saved: @escaping (MeshConfig) -> Void = { _ in },
        submitted: @escaping (String, MeshConfig) -> Void = { _, _ in },
        retried: @escaping (MeshConfig) -> Void = { _ in },
        canReconnect: @escaping (MeshConfig) -> Bool = { _ in false }
    ) -> MeshSetupState {
        MeshSetupState(stored: stored,
                       save: saved,
                       submit: { key, config in submitted(key, config) },
                       retry: { config in retried(config) },
                       canReconnect: canReconnect)
    }

    private func setEndpoint(_ sut: MeshSetupState, host: String, port: String = "") {
        sut.gatewayHost = host
        sut.gatewayPort = port
    }

    /// 已存的规范 URL 要拆回两个字段，端口由 scheme 的默认归一出来。
    func testStoredGatewayIsSplitIntoHostAndPort() {
        let stored = MeshConfig(controlURLString: "", gatewayURLString: "https://gw.example")
        let sut = state(stored: stored)

        XCTAssertEqual(sut.gatewayHost, "gw.example")
        XCTAssertEqual(sut.gatewayPort, "443")
        XCTAssertNil(sut.gatewayHostProblem)
        XCTAssertNil(sut.gatewayPortProblem)
    }

    /// 裸 IP 是 `tailscale ip -4` 的输出，也就是输入框提示里让用户去复制的那一行。
    /// 主机填进去、端口留空时，按 scheme 的同一套归一补默认值。
    func testHostOnlyGatewayUsesTheSchemeDefault() async {
        let sut = state()

        sut.controlURL = "https://example:8443"
        sut.gatewayHost = "100.64.0.1"
        sut.gatewayPort = ""
        sut.tailnetKey = "hskey-auth-x"
        XCTAssertTrue(sut.canSubmit)
        XCTAssertEqual(sut.config.gatewayURLString, "http://100.64.0.1:3081")

        await sut.saveAndConnect()

        XCTAssertEqual(sut.gatewayHost, "100.64.0.1")
        XCTAssertEqual(sut.gatewayPort, "3081", "保存回填的是实际生效的端口")
    }

    /// 端口留空沿用 `MeshConfig.gatewayBaseURL` 的既有 scheme 规则，不能一律 3081。
    func testEmptyPortUsesTheExistingHTTPSDefault() {
        let stored = MeshConfig(controlURLString: "", gatewayURLString: "https://gw.example")
        let sut = state(stored: stored)

        XCTAssertEqual(sut.gatewayPort, "443")
        sut.gatewayPort = ""
        XCTAssertEqual(sut.config.gatewayURLString, "https://gw.example:443")
        XCTAssertNil(sut.gatewayPortProblem, "空端口不是非法端口")
    }

    /// 从单 URL 旧草稿拆出来时，path / query 仍是同一份地址的一部分，改端口不能丢它们。
    func testEditingPortKeepsPathAndQuery() {
        let stored = MeshConfig(controlURLString: "",
                                gatewayURLString: "http://100.64.0.1:3081/base?x=1")
        let sut = state(stored: stored)

        sut.gatewayPort = "3082"

        XCTAssertEqual(sut.config.gatewayURLString, "http://100.64.0.1:3082/base?x=1")
        XCTAssertTrue(sut.hasEndpointChange)
    }

    /// 主机与端口的错误各自有可判定的状态；非法草稿不能提交。
    func testHostAndPortProblemsExplainThemselves() {
        let sut = state()
        sut.controlURL = "https://example:8443"
        sut.tailnetKey = "hskey-auth-x"
        sut.gatewayHost = ""
        XCTAssertEqual(sut.gatewayHostProblem, .hostEmpty)

        for raw in ["bad host", "bad/host", "a%20b", "foo_bar", "999.999.999.999", "[not-ipv6]"] {
            sut.gatewayHost = raw
            XCTAssertEqual(sut.gatewayHostProblem, .hostInvalid, raw)
            XCTAssertFalse(sut.canSubmit, "非法主机不该可提交：\(raw)")
        }

        for raw in ["100.64.0.1", "gw.local", "[2001:db8::1]"] {
            sut.gatewayHost = raw
            XCTAssertNil(sut.gatewayHostProblem, raw)
        }

        sut.gatewayHost = "100.64.0.1"
        for raw in ["0", "65536", "abc", "-1"] {
            sut.gatewayPort = raw
            XCTAssertEqual(sut.gatewayPortProblem, .portOutOfRange, raw)
            XCTAssertFalse(sut.canSubmit, "非法端口不该可提交：\(raw)")
        }

        sut.gatewayPort = "3082"
        XCTAssertNil(sut.gatewayPortProblem)
        XCTAssertTrue(sut.canSubmit)
    }

    /// 只补了默认端口或首尾空白，规范化 URL 没变；这不该算换地址。
    func testWhitespaceAndDefaultPortDoNotCountAsChange() {
        let stored = MeshConfig(controlURLString: "", gatewayURLString: "http://100.64.0.1:3081")
        let sut = state(stored: stored)

        sut.gatewayHost = "  100.64.0.1  "
        sut.gatewayPort = ""
        XCTAssertFalse(sut.hasEndpointChange, "空白 / 默认端口补全不是换地址")
        XCTAssertEqual(sut.config.gatewayURLString, "http://100.64.0.1:3081")

        sut.gatewayPort = "3082"
        XCTAssertTrue(sut.hasEndpointChange)
    }

    /// 落盘的那一份与交给连接域的那一份必须是同一份。
    ///
    /// 写成两次构造（一次 save、一次 load 再交出去）时，两份会在「存成功、读失败」这类
    /// 时刻分叉 —— 而界面显示的是草稿，谁也不会怀疑连的是另一份。
    func testSavedAndSubmittedAreTheSameConfig() async {
        var saved: [MeshConfig] = []
        var submitted: [MeshConfig] = []
        let sut = state(saved: { saved.append($0) }, submitted: { _, config in submitted.append(config) })

        sut.controlURL = "https://example:8443"
        setEndpoint(sut, host: "100.64.0.1", port: "3081")
        sut.tailnetKey = "hskey-auth-x"
        await sut.saveAndConnect()

        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(submitted.count, 1)
        XCTAssertEqual(saved.first, submitted.first, "存的和连的必须是同一份配置")
    }

    /// 密钥先捕获再清空 —— 提交是异步的，顺序反了提交的永远是空串。
    func testKeyIsHandedOverBeforeTheFieldIsCleared() async {
        var keys: [String] = []
        let sut = state(submitted: { key, _ in keys.append(key) })

        sut.controlURL = "https://example:8443"
        setEndpoint(sut, host: "100.64.0.1", port: "3081")
        sut.tailnetKey = "hskey-auth-x"
        await sut.saveAndConnect()

        XCTAssertEqual(keys, ["hskey-auth-x"])
        XCTAssertEqual(sut.tailnetKey, "", "提交之后输入框该空")
    }

    /// 重试用**存下来的**那份，不是草稿：用户改了地址却没保存，重试不该偷偷按新的连。
    func testRetryUsesTheStoredConfigNotTheDraft() async {
        let stored = MeshConfig(controlURLString: "https://stored:8443",
                                gatewayURLString: "http://100.64.0.1:3081")
        var retried: [MeshConfig] = []
        let sut = state(stored: stored, retried: { retried.append($0) })

        sut.controlURL = "https://draft:8443"
        setEndpoint(sut, host: "100.64.0.2", port: "3082")
        await sut.retryMesh()

        XCTAssertEqual(retried, [stored])
    }

    /// 控制面必须是 https —— 明文控制面配不上证书。这条判在配置本身（`isComplete`），
    /// 组网段只把它与「密钥非空」与起来。
    func testControlPlaneMustBeHTTPS() {
        let sut = state()
        sut.tailnetKey = "hskey-auth-x"
        sut.controlURL = "http://example:8443"
        setEndpoint(sut, host: "100.64.0.1", port: "3081")
        XCTAssertFalse(sut.canSubmit, "控制面是 http 时不该可提交")

        sut.controlURL = "https://example:8443"
        XCTAssertTrue(sut.canSubmit, "换成 https 后可提交")
    }

    /// 能不能提交跟着规则走：没有密钥不行，两格地址不成形也不行。
    func testCanSubmitFollowsTheRule() {
        let sut = state()
        XCTAssertFalse(sut.canSubmit, "空输入不该可提交")

        sut.tailnetKey = "hskey-auth-x"
        XCTAssertFalse(sut.canSubmit, "地址不成形也不该可提交")

        sut.controlURL = "https://example:8443"
        setEndpoint(sut, host: "100.64.0.1", port: "3081")
        XCTAssertTrue(sut.canSubmit)
    }

    /// 盘上那份填进来时，两格与「重试要用的那份」一起换。
    ///
    /// 三样都要断言：只测其中一样时，漏填的那两处照样全绿 —— 而它们的症状不同
    /// （草稿空着会让人以为没配过，`stored` 没换则重试连的是旧地址）。
    func testAdoptingStoredFillsBothFieldsAndTheStoredCopy() {
        let sut = state()
        XCTAssertEqual(sut.gatewayHost, "", "起点是未配置的形状")

        let config = MeshConfig(controlURLString: "https://stored:8443",
                                gatewayURLString: "http://stored:3081")
        sut.adoptStored(config)

        XCTAssertEqual(sut.controlURL, "https://stored:8443", "控制面那格要填")
        XCTAssertEqual(sut.gatewayHost, "stored", "主机那格要填")
        XCTAssertEqual(sut.gatewayPort, "3081", "端口那格要填")
        XCTAssertEqual(sut.stored, config, "重试要用的那份也是它")
    }

    /// 从盘上读：读得到就填，读坏了不填。
    ///
    /// 两个方向都测，因为「读坏了也填」和「读坏了不填」在正常盘上都表现为「填了」——
    /// 只有损坏态才分得开。而它的症状是误导：坏掉的配置被填进草稿，用户会以为
    /// 「我配过了，是网不通」，实际该做的是重填。
    func testAdoptingFromDiskFillsOnlyWhenItCanBeRead() {
        let suite = UserDefaults(suiteName: "mesh-setup-test-\(UUID().uuidString)")!
        defer { suite.removePersistentDomain(forName: suite.description) }

        // ① 盘上什么都没有：草稿保持未配置的形状。
        let empty = state()
        empty.adoptStoredFromDisk(suite)
        XCTAssertEqual(empty.gatewayHost, "", "没配过就不该凭空长出一个地址")

        // ② 盘上是好的：填。
        let config = MeshConfig(controlURLString: "https://disk:8443",
                                gatewayURLString: "http://disk:3081")
        config.save(suite)
        let good = state()
        good.adoptStoredFromDisk(suite)
        XCTAssertEqual(good.gatewayHost, "disk", "读得到就该填")
        XCTAssertEqual(good.gatewayPort, "3081")
        XCTAssertEqual(good.stored, config, "重试要用的那份也跟着换")

        // ③ 盘上坏了：不填。
        let key = suite.dictionaryRepresentation().keys.first { $0.hasPrefix("mesh.") }
        XCTAssertNotNil(key, "先确认配置真的落盘了，否则这一支测的是空盘")
        suite.set("not json", forKey: key!)
        let damaged = state()
        damaged.adoptStoredFromDisk(suite)
        XCTAssertEqual(damaged.gatewayHost, "", "读坏了不该填 —— 那会让用户以为配过了")
        XCTAssertEqual(damaged.stored, MeshConfig(controlURLString: "", gatewayURLString: ""),
                       "坏配置也不能进「重试要用的那份」")
    }

    /// 已有可重连凭据时，只改端口、不填新 key 也能保存；保存与 retry 收到同一份新 config。
    func testPortChangeWithCredentialSavesAndRetriesWithoutNewKey() async {
        let stored = MeshConfig(controlURLString: "https://stored:8443",
                                gatewayURLString: "http://100.64.0.1:3081")
        var saved: [MeshConfig] = []
        var submitted: [String] = []
        var retried: [MeshConfig] = []
        let sut = state(stored: stored, saved: { saved.append($0) },
                        submitted: { key, _ in submitted.append(key) },
                        retried: { retried.append($0) },
                        canReconnect: { _ in true })

        sut.gatewayPort = "3082"
        XCTAssertTrue(sut.canSubmit)
        XCTAssertTrue(sut.willReconnectWithExistingCredential)
        XCTAssertFalse(sut.hasControlPlaneChange)

        await sut.saveAndConnect()

        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved.first?.gatewayURLString, "http://100.64.0.1:3082")
        XCTAssertEqual(retried, saved, "保存与重连必须是同一份配置")
        XCTAssertTrue(submitted.isEmpty, "无新 key 时不能调用 submitKey")
        XCTAssertEqual(sut.tailnetKey, "")
    }

    /// 没有任何可重连凭据时，空 key 仍然不能保存；首次接入规则不变。
    func testEndpointChangeWithoutCredentialStillNeedsKey() async {
        let stored = MeshConfig(controlURLString: "https://stored:8443",
                                gatewayURLString: "http://100.64.0.1:3081")
        var saved: [MeshConfig] = []
        let sut = state(stored: stored, saved: { saved.append($0) }, canReconnect: { _ in false })

        sut.gatewayPort = "3082"
        XCTAssertFalse(sut.canSubmit)
        XCTAssertFalse(sut.willReconnectWithExistingCredential)
        await sut.saveAndConnect()
        XCTAssertTrue(saved.isEmpty, "空 key 且没有凭据时不应落盘")
    }

    /// 换了控制面就不能复用旧身份；即使无控制面记录的 `matches` 会返回 true也不行。
    func testControlPlaneChangeNeedsNewKeyEvenWithCredential() async {
        let stored = MeshConfig(controlURLString: "https://old.example:8443",
                                gatewayURLString: "http://100.64.0.1:3081")
        var submitted: [(String, MeshConfig)] = []
        var retried: [MeshConfig] = []
        let sut = state(stored: stored, submitted: { submitted.append(($0, $1)) },
                        retried: { retried.append($0) }, canReconnect: { _ in true })

        sut.controlURL = "https://new.example:8443"
        sut.gatewayPort = "3082"
        XCTAssertTrue(sut.hasControlPlaneChange)
        XCTAssertFalse(sut.canSubmit, "换控制面后无 key 不能提交")
        XCTAssertFalse(sut.willReconnectWithExistingCredential)

        sut.tailnetKey = "hskey-auth-new"
        XCTAssertTrue(sut.canSubmit)
        await sut.saveAndConnect()
        XCTAssertEqual(submitted.count, 1)
        XCTAssertEqual(submitted.first?.0, "hskey-auth-new")
        XCTAssertTrue(retried.isEmpty, "换控制面的提交不能偷走 retry 路径")
    }

    /// 用户明确贴了新 key 时新 key 优先；即使 URL 未变，也要走重新接入。
    func testNewKeyTakesPrecedenceEvenWhenURLIsUnchanged() async {
        let stored = MeshConfig(controlURLString: "https://stored:8443",
                                gatewayURLString: "http://100.64.0.1:3081")
        var submitted: [String] = []
        var retried: [MeshConfig] = []
        let sut = state(stored: stored, submitted: { key, _ in submitted.append(key) },
                        retried: { retried.append($0) }, canReconnect: { _ in true })

        sut.tailnetKey = "hskey-auth-new"
        XCTAssertFalse(sut.hasEndpointChange)
        XCTAssertFalse(sut.willReconnectWithExistingCredential)
        XCTAssertTrue(sut.canSubmit)

        await sut.saveAndConnect()
        XCTAssertEqual(submitted, ["hskey-auth-new"], "新 key 必须优先 submitKey")
        XCTAssertTrue(retried.isEmpty)
    }

    /// 有凭据但 URL 没变：可以保存（落盘 / 回填），但不能凭空拆旧连接。
    func testNoEndpointChangeWithCredentialSavesWithoutReconnect() async {
        let stored = MeshConfig(controlURLString: "https://stored:8443",
                                gatewayURLString: "http://100.64.0.1:3081")
        var saved: [MeshConfig] = []
        var submitted: [String] = []
        var retried: [MeshConfig] = []
        let sut = state(stored: stored, saved: { saved.append($0) },
                        submitted: { key, _ in submitted.append(key) },
                        retried: { retried.append($0) }, canReconnect: { _ in true })

        XCTAssertTrue(sut.canSubmit)
        XCTAssertFalse(sut.hasEndpointChange)
        XCTAssertFalse(sut.willReconnectWithExistingCredential)

        await sut.saveAndConnect()
        XCTAssertEqual(saved.count, 1)
        XCTAssertTrue(submitted.isEmpty)
        XCTAssertTrue(retried.isEmpty, "没变地址就不该重建节点")
    }

    /// 没有 key 也没有凭据时，连「原样保存」也没有动作来源 —— 不能提交。
    func testNoKeyAndNoCredentialCannotSave() {
        let stored = MeshConfig(controlURLString: "https://stored:8443",
                                gatewayURLString: "http://100.64.0.1:3081")
        let sut = state(stored: stored, canReconnect: { _ in false })
        XCTAssertFalse(sut.canSubmit)
    }

    /// 控制面只差尾斜杠不是换控制面：ControlPlaneRecord 的归一语义。
    func testControlPlaneTrailingSlashIsNotAChange() {
        let stored = MeshConfig(controlURLString: "https://stored:8443",
                                gatewayURLString: "http://100.64.0.1:3081")
        let sut = state(stored: stored, canReconnect: { _ in true })
        sut.controlURL = "https://stored:8443/"
        XCTAssertFalse(sut.hasControlPlaneChange)
    }

    /// 只改 host、不改端口，也要走已有凭据的 retry —— host 与 port 共用规范化 URL 比较。
    func testHostChangeWithCredentialSavesAndRetries() async {
        let stored = MeshConfig(controlURLString: "https://stored:8443",
                                gatewayURLString: "http://100.64.0.1:3081")
        var retried: [MeshConfig] = []
        let sut = state(stored: stored, retried: { retried.append($0) },
                        canReconnect: { _ in true })

        sut.gatewayHost = "100.64.0.2"
        XCTAssertTrue(sut.hasEndpointChange)
        XCTAssertTrue(sut.willReconnectWithExistingCredential)

        await sut.saveAndConnect()
        XCTAssertEqual(retried.map(\.gatewayURLString), ["http://100.64.0.2:3081"])
    }
}
