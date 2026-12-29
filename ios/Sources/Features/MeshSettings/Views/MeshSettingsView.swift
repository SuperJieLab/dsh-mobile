import SwiftUI

/// 组网设置：两台机器之间的路径（组网服务地址、网关地址、接入密钥）与节点五态。
/// 与配对屏分开，因为换的不是同一件事：配对换**身份**（一次性，未配对时才有意义），
/// 本文件只是渲染段：草稿由 `MeshSettingsAssembler` 造，节点事实由 `store` 给。
struct MeshSettingsView: View {
    @Bindable var setup: MeshSetupState
    /// 节点五态与「配置读坏了」的来源。只读 —— 动手的入口在 `setup`。
    let store: MeshStore

    var body: some View {
        Form {
            Section("组网") {
                // 存过但读不出来：与「从没配过」分开说，否则用户会去查证书而不是重填。
                if store.storedConfigDamaged {
                    Text("保存的组网配置读取失败，请重新填写下面两项再保存。")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }

                switch store.nodeState {
                case .noIdentity:
                    Text("填接入密钥就能接入。组网服务留空即用官方 Tailscale；网关地址填 Mac 的虚拟网 IP。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                case .registering:
                    HStack { ProgressView(); Text("注册中…") }

                case .running:
                    // `.running` 只说明「上次注册过、这次不必重新注册」—— 冷启动时状态机在
                    // `up()` **之前**就给出它（判据只是状态目录可读），而 tsnet 此刻可能正
                    // 卡在连控制面。**绿勾必须等隧道真的建成**，判据是 `phase`：
                    // `.running` 加「还没有隧道产物」会被折成 `.connecting`。
                    if case .ready = store.phase {
                        Label("已入虚拟网", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        HStack { ProgressView(); Text("正在接入虚拟网…") }
                    }

                case .failed(.badKey):
                    Text("这把密钥无效或已过期：去后台重新生成一把，贴回上面的输入框再保存。")
                        .foregroundStyle(.red)

                case .failed(.needsAuthKey):
                    Text("这台设备在本地的节点身份不在了。去组网服务后台生成一把接入密钥，贴到上面再保存。")
                        .foregroundStyle(.red)

                case .failed(.pendingApproval):
                    Text("设备已登记，正在等管理员批准。批准后会自动连上，不必换密钥。")
                        .foregroundStyle(.orange)

                case .failed(.unreachable):
                    Text("组网服务不可达。确认网关地址填对；自建服务还要 iPhone 已信任它的 CA 描述文件。")
                        .foregroundStyle(.red)
                }

                TextField("留空 = 官方 Tailscale（https://controlplane.tailscale.com）",
                          text: $setup.controlURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                LabeledContent("对端 IP / 主机") {
                    TextField("Mac 的虚拟网 IP", text: $setup.gatewayHost)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .multilineTextAlignment(.trailing)
                }
                if let problem = setup.gatewayHostProblem {
                    Text(meshEndpointProblemText(problem))
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                LabeledContent("端口") {
                    TextField("留空用当前 scheme 默认", text: $setup.gatewayPort)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
                if let problem = setup.gatewayPortProblem {
                    Text(meshEndpointProblemText(problem))
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                // 明文展示（用户要求）：key 要「看得见才敢确认贴对了」，粘错是排障的主要
                // 嫌疑；个人设备场景下明文可接受（凭证本就存沙盒明文）。
                TextField("接入密钥（tskey-auth-… 或 hskey-auth-…）", text: $setup.tailnetKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                HStack {
                    Button(saveButtonTitle) {
                        Task { await setup.saveAndConnect() }
                    }
                    .disabled(!setup.canSubmit)

                    // 没有身份、手里又没有票时不给这个按钮 —— 重试一百次也不会成功，
                    // 只会制造「点了没反应」。那条路由上面的文案引导去填票。
                    if case .failed(let failure) = store.nodeState, failure != .needsAuthKey {
                        Button("重试") {
                            Task { await setup.retryMesh() }
                        }
                    }
                }
            }
        }
        .navigationTitle("组网")
    }

    private var saveButtonTitle: String {
        if setup.willReconnectWithExistingCredential { return "保存并重新连接" }
        return setup.tailnetKey.isEmpty ? "保存" : "保存并接入"
    }
}
