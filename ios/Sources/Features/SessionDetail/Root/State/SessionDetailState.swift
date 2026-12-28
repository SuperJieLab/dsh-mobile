/**
 * 会话详情这一屏的容器：由哪些部件构成，跨部件的值怎么折。
 *
 * **不取数、不判断业务值**：出现 `Task` 或 `async` 成员即越界（编排归部件自己）。
 * 折值只在「要组合两处」或「同一个值被读两处以上」时做，其余读穿到部件。
 */
import Foundation

@MainActor
final class SessionDetailState {

    /// 这一屏认的会话身份与标题。**只要这两格** —— 摘要里的 `blank` / `origin` / 时间戳
    /// 这一屏一个都不读，留着它们等于让每个调用方先凑一份完整摘要（新建会话就凑不出来）。
    let sessionId: String
    /// 会话标题；没有（新建的空会话）时界面显示「会话」。
    let title: String?
    /// 这一屏的排版缓存。随状态一起生灭 —— 关掉会话，它缓存过的源文跟着释放。
    let markdownCache = SessionMarkdownCache()
    let sync: SessionSync
    let catalog: ModelCatalogState
    let commands: CommandDirectory
    let permission: PermissionState
    let composer: ComposerState
    /// 组网事实的来源（节点五态、路径、配置读坏）—— 这一屏只读，配置入口在设置页。
    let store: MeshStore
    /// App 级的待答表 —— 这一屏只读它按会话分出来的那一栏。
    let approvals: ApprovalStore
    /// App 级的提问表 —— 与审批并列，同样是只读那一栏。
    let questions: QuestionStore
    /// 「登录已失效」的一次性提示 —— 只提示，不动凭证。
    /// **App 级持有、两屏共用**：详情里点了「知道了」，列表那条也一起收起来。
    let loginExpired: LoginExpiredFlag

    /// 宿主通知的退订句柄 —— 这一屏离屏时要还回去，否则每开一次就多一个永久听众。
    @ObservationIgnored private var stopWatching: (() -> Void)?

    init(client: RpcClient,
         sessionId: String,
         title: String?,
         link: LongConnection,
         store: MeshStore,
         approvals: ApprovalStore,
         questions: QuestionStore,
         control: ControlStream? = nil,
         loginExpired: LoginExpiredFlag,
         host: HostNotifications) {
        self.sessionId = sessionId
        self.title = title
        self.store = store
        self.approvals = approvals
        self.questions = questions
        self.loginExpired = loginExpired
        sync = SessionSync(client: client, sessionId: sessionId, link: link, control: control)
        // 先落成局部量：闭包的 `weak` 那一格只接受标识符。
        let catalogState = ModelCatalogState { try await fetchCatalog(client) }
        let directory = CommandDirectory { try await fetchCommands(client, agentId: sessionId) }
        let permissionState = PermissionState(
            fetch: { try await fetchPermission(client) },
            select: { try await selectPermission(client, agentId: sessionId, preset: $0) }
        )
        catalog = catalogState
        commands = directory
        permission = permissionState
        composer = ComposerState()
        // 宿主通知的三条去路：三条目录各自刷一次。**订阅在这一屏、分派在 App 级** ——
        // 账号失效与「哪一屏在看」无关，所以标志不在这里置位（`HostNotifications` 管）。
        // 容器只造不取数，所以三个动作都是同步入口（内部各起一次重拉）。
        stopWatching = host.subscribe { [weak catalogState, weak directory, weak permissionState] route in
            switch route {
            case .models: catalogState?.reloadSoon()
            case .commands: directory?.reloadSoon()
            case .permissions: permissionState?.noteCatalogChanged()
            // 账号失效归标志（`HostNotifications` 管），未处理的分派处已留痕 —— 这里都不做事。
            case .accountExpired, .unhandled: break
            }
        }
        // 事件类型的转发接线：编排只负责「每来一条就叫一声」，判断哪几类算数归权限域。
        // 弱捕获：这一屏离屏后容器与部件一起走，闭包不该把它们吊住。
        sync.onLiveEventType = { [weak permissionState] type in
            permissionState?.noteLiveEvent(type: type)
        }
        // 当前档走投影：`permissions.currentValue` 到了就更新，不等目录重拉。
        sync.onProjectionValues = { [weak permissionState] values in
            permissionState?.noteProjection(values)
        }
    }

    /// 功能条四格的值 —— 从编排取数转成显示值的唯一一处。
    ///
    /// 兜底规则：选中值 ?? 目录默认 ?? 未知。目录默认只为「重拉期间不闪成未知」；
    /// 等级名与模型名读同一个 `shown`，两处各取一份会出现「模型是 A、等级是 B」。
    func stripModel() -> ComposerStripModel {
        let shown = sync.displayedModel ?? catalog.lastKnownDefault
        return ComposerStripModel.make(
            phase: sync.phase,
            // `.awaitingMesh` 这一格的说法由组网处境定 ——「等」只在真在注册时准确。
            mesh: store.phase,
            carrier: meshPath,
            usage: sync.usage,
            // 目录里查得到就用显示名（「DeepSeek V4.1 Flash」），查不到退回 id ——
            // 只读 id 会让功能条与选择面显示两个名字。
            modelName: shown.flatMap { catalog.displayName(for: $0.model) } ?? modelDisplayName(shown),
            effortName: catalog.effortLabel(for: shown),
            // 档位名由权限域算好（宿主给的自定义名要原样用），这一层只取它的显示字。
            // `nil` 透传下去：没有权限服务的装配里那一格不该出现。
            permissionName: permission.showsCell
                ? permission.currentLabel?.text ?? PermissionState.unknownLabel
                : nil
        )
    }

    /// 内容还没到 —— 此刻不挂 List（理由见视图：空列表先出现会让初始布局落在顶部）。
    var isTranscriptEmpty: Bool { sync.eventCount == 0 }

    /// 顶部「正在运行」的读法：读全部 snapshot 节点（含 hidden）的 assistant 与 tool 状态，
    /// 不用只含可见节点的 `sync.nodes`。
    var hasRunningActivity: Bool {
        SessionActivity.hasRunningActivity(in: sync.snapshot.nodes)
    }

    /// 本会话还挂着的卡。表按会话分组，这一屏只取这一栏。
    var pendingApprovals: [ApprovalTable.Entry] { approvals.pending(in: sessionId) }

    /// 这一屏还挂着的问题，按到达顺序。
    var pendingQuestions: [QuestionTable.Entry] { questions.pending(in: sessionId) }

    /// 这一屏的问题提示（"已投递"这类），没有时是 nil。
    var questionNotice: String? { questions.notice(for: sessionId) }

    /// 离屏时还回那个听众。由视图的 `onDisappear` 调 —— 容器自己没有生命周期钩子。
    func stopWatchingUpstream() {
        stopWatching?()
        stopWatching = nil
    }

    /// 这一屏的审批提示（"已过期"这类），没有时是 nil。
    var notice: String? { approvals.notice(for: sessionId) }

    /// 徽章与网络 sheet 读的路径投影 —— 同一个值三处读，折在这里一处。
    var meshPath: CarrierPath? { store.meshPath }
    /// 节点五态。
    var nodeState: TailnetNodeState { store.nodeState }
    /// 存过的组网配置读不出来。
    var configDamaged: Bool { store.storedConfigDamaged }
}
