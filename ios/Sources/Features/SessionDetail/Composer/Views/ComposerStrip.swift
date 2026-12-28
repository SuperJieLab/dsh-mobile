import Foundation

/// 会话控制显示值（旧名 ComposerStripModel）—— 顶部状态带与底部当前值共用的纯值。
///
/// 各格分开：网络格单独成类型，因为它的映射是唯一有分歧的地方（异常靠文字、不靠图标）；
/// 其余几格只是一段文案。分开之后测试可以对每一格单独下断言。
struct ComposerStripModel: Equatable {

    let network: Network
    /// 模型名，不含等级。宿主用「选中值 ?? 目录默认值 ?? 未知」算好 —— 那条兜底规则在
    /// `ModelCatalogState.lastKnownDefault` 上，宿主与格子读的必须是同一份。
    let modelName: String
    /// 当前推理等级的名字；`nil` = 这个模型没有档位（或名字还不可知）。
    let effortName: String?
    /// 权限格的那一段：当前档的名字，宿主不知道时是 `--`。**`nil` = 这个装配没有权限服务**，
    /// 整格不画。
    let permissionName: String?
    /// 模型格最终显示的那一段：「模型名 · 等级名」，没有等级时就是模型名。
    ///
    /// 拼接放在这里而不是视图里：要不要带分隔符、带什么，是判定不是渲染；
    /// 放在 `Text(...)` 里就会有两个地方各拼一份。
    var modelLabel: String {
        effortName.map { "\(modelName) · \($0)" } ?? modelName
    }
    /// 占用格文案：有读数 `15%`，没有 `--`。
    let usageText: String
    /// 占用格是否为空 —— 空的时候灰显，点开说明原因。
    let usageIsEmpty: Bool

    enum Tone: Equatable {
        /// 常态：次要色。
        case normal
        /// 需要看一眼：具体语义色由状态带 / 连接提示决定（中继 info、断连 danger）。
        case attention
    }

    struct Network: Equatable {
        let text: String
        let systemImage: String
        let tone: Tone
    }
}

extension ComposerStripModel {

    /// 控制显示值的唯一映射入口 —— 顶部状态带 / 底部当前值与测试都从这里拿值。
    ///
    /// `permissionName` 的默认值是 `nil`（整格不画）：漏传时宁可不显示，也不显示一个假档位。
    static func make(phase: ConnectionPhase,
                     mesh: MeshPhase,
                     carrier: CarrierPath?,
                     usage: UsagePayload?,
                     modelName: String,
                     effortName: String? = nil,
                     permissionName: String? = nil) -> ComposerStripModel {
        ComposerStripModel(network: network(phase: phase, mesh: mesh, carrier: carrier),
                           modelName: modelName,
                           effortName: effortName,
                           permissionName: permissionName,
                           usageText: usage?.percentText ?? "--",
                           usageIsEmpty: usage == nil)
    }

    /// 网络格。`.waiting` 一律写「重连中…」而不是保留「直连」：32pt 的格里图标与颜色的面积
    /// 都太小，异常必须靠**文字**传出来。`.ready` 而路径未知时写「已连接」—— 路径未知不等于
    /// **`.awaitingMesh` 的说法取决于组网为什么没就绪**：「等」只在真在注册时准确，组网已
    /// 内部而非私有：连接详情的「状态」那一行也读它（传 `carrier: nil`）。
    static func network(phase: ConnectionPhase,
                        mesh: MeshPhase?,
                        carrier: CarrierPath?) -> Network {
        switch phase {
        case .awaitingMesh:
            return awaitingMeshCell(mesh)
        case .waiting:
            return Network(text: "重连中…", systemImage: "wifi.slash", tone: .attention)
        case .connecting, .idle:
            return Network(text: "连接中…",
                           systemImage: "arrow.triangle.2.circlepath",
                           tone: .normal)
        case .ready:
            switch carrier {
            case .relay:
                return Network(text: carrierPathText(.relay),
                               systemImage: "personalhotspot",
                               tone: .attention)
            case .direct:
                return Network(text: carrierPathText(.direct),
                               systemImage: "arrow.left.arrow.right",
                               tone: .normal)
            case nil:
                return Network(text: "已连接", systemImage: "checkmark.circle", tone: .normal)
            }
        }
    }

    /// 「还没有可连的地址」这一格该说什么 —— 由组网那一步的处境定。
    ///
    /// 三档的区别是**用户该做什么**：`.connecting` 只需等；`needsSetup` 要去填地址；
    /// `failed` 要去查配置或证书。合成一句「等组网…」就把后两种说成了第一种。
    private static func awaitingMeshCell(_ mesh: MeshPhase?) -> Network {
        guard let mesh else {
            // 消费方另有地方说组网：这里只报「没连上」这个连接层事实。
            return Network(text: "未连接", systemImage: "bolt.horizontal.circle", tone: .attention)
        }
        switch mesh {
        case .needsSetup:
            return Network(text: "未配置组网", systemImage: "gearshape", tone: .attention)
        case .connecting:
            return Network(text: "等组网…",
                           systemImage: "antenna.radiowaves.left.and.right",
                           tone: .normal)
        case .ready:
            // 矛盾态：组网已就绪却还没有地址 —— 下一拍 `connect` 就会拿到。
            // 说成「连接中」而不是「等组网」：等的对象已经没有了。
            return Network(text: "连接中…",
                           systemImage: "arrow.triangle.2.circlepath",
                           tone: .normal)
        case .failed(.badKey), .failed(.needsAuthKey):
            // 两种都要用户动手（换一把 / 造一把），所以同一句话足够。
            return Network(text: "组网密钥无效", systemImage: "key.slash", tone: .attention)
        case .failed(.pendingApproval):
            return Network(text: "等待批准", systemImage: "hourglass", tone: .normal)
        case .failed(.unreachable):
            return Network(text: "组网不可达",
                           systemImage: "wifi.exclamationmark",
                           tone: .attention)
        }
    }
}

