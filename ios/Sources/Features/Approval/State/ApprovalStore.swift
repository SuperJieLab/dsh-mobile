/**
 * 待答审批的宿主：持表、发布给界面、把一次应答的三种结局翻成卡片状态。
 *
 * 判定在 `ApprovalTable`。它与 App 同寿 —— 停在列表时表照样在长。应答不带幂等键：
 * 上游对已结算的事件是幂等 no-op，重发不会二次投递，也不会报错。
 */
import Foundation

/// 发一次应答。收成一行是为了三种结局能被分别注入。
///
/// `clientId` 是「这条审批是在哪条流上看到的」—— 网关据此判这次应答是不是那条流的主人在答。
/// 它由 `ApprovalStore` 从流上读出来传进来，本协议不负责取。
@MainActor
protocol ApprovalAnswering {
    func answer(eventId: String, decision: ApprovalDecision, clientId: String) async throws
}

/// 生产实现：走 `$events/result`。
/// `ok` 只意味着**已交给上游**（结算或幂等 no-op）。应答者以这一次回包为准：成功即当场撤卡，
/// 因为上游收口时先摘掉自己的投递、再广播 `cancel`，这一端等不到撤回帧。
@MainActor
struct GatewayApprovalAnswerer: ApprovalAnswering {
    let client: RpcClient

    func answer(eventId: String, decision: ApprovalDecision, clientId: String) async throws {
        let response: RemoteEventResultResponse = try await client.perform(
            RemoteEventResultRequest(
                clientId: clientId, eventId: eventId,
                outcome: .result(.approval(decision))
            )
        )
        guard response.ok == true else {
            throw RpcClientError.malformedResponse(detail: "$events/result: ok")
        }
        // 「批了但对面没动」是这一屏最典型的投诉形状，而它的两种成因（没投递出去 /
        // 投递了但上游没接）在界面上完全一样。这一行钉住的是**已经投递**这一半。
        Log.info(Log.Module.session, "approval-answer delivered",
                 ["approval": eventId, "decision": decision.rawValue])
    }
}

/// 待答表要的订阅面：三种信号、三个入口。
///
/// **收窄到三个具名方法而不是一个 `onCargo(type:)`**：`"waterfall"` / `"cancel"` 这两个
/// 线上名字只该出现在 `EventsStream` 的货物判别里。写在协议上之后，审批域不再认识 kind 字符串，
/// 拼错一个名字会编译失败，而不是静默地永远收不到。
///
/// 三个口都给退订 token：多读者必须能退订，而「消费者都是 App 级」是当下的处境，
/// 不是这个口该有的形状。本域的消费者确实与进程同寿（`attach` 里丢弃 token），所以它现在不退。
@MainActor
/// `$events` 的两类待答调用与宿主通知 —— 由 `EventsPendingSink` 从通信域适配而来。
///
/// **分派归实现方**：`onApproval` 与 `onQuestion` 各自只送自己那一类，调用方不必再判
/// `event`。两个域订阅同一个 sink 实例，于是「哪条货物属于谁」只有一处判断。
protocol PendingEventSink {
    /// 这条流在网关那里的登记键；还没有过 `ready`（或流已经收起）时为 `nil`。
    ///
    /// 应答必须把它带上 —— 网关按它判「这条审批是不是你的」。没有它就只能不发：
    /// 一次注定被拒的请求会让卡片停在「网关拒绝了」那种状态上，而那说的不是事实。
    var clientId: String? { get }

    /// 一条工具审批。
    @discardableResult
    func onApproval(_ handler: @escaping (JSONValue) -> Void) -> () -> Void
    /// 一条上游提问。
    @discardableResult
    func onQuestion(_ handler: @escaping (JSONValue) -> Void) -> () -> Void
    /// 一条撤回 —— 两类共用，只带 `eventId`。
    @discardableResult
    func onCancel(_ handler: @escaping (JSONValue) -> Void) -> () -> Void
    @discardableResult
    func onReady(_ handler: @escaping () -> Void) -> () -> Void
    /// 一条宿主通知（名字与参数原样）。
    @discardableResult
    func onEmit(_ handler: @escaping (String, JSONValue) -> Void) -> () -> Void
}

@MainActor
@Observable
final class ApprovalStore {

    /// 一张卡的应答进展。没有这一项 = 还没动过（也就可以按）。
    /// 三态的定义在 `AnswerProgress`（提问那一侧读的是同一份）。
    ///
    /// 留这个别名不动调用方：卡片视图与既有测试都写的是 `AnswerState`，
    /// 为名词统一去改三个视图与两个测试文件，收益不抵改动面。
    typealias AnswerState = AnswerProgress

    /// 表本身发布出去：它一变，读它的视图就重算。不另存一份镜像 ——
    /// 两份数据会有「谁先更新」的问题，而这里没有第二个写者。
    private var table = ApprovalTable()
    private(set) var states: [String: AnswerState] = [:]
    /// 每个会话最近一句话（「已投递」「这条已经不在了」）。新卡到达即清 —— 说明讲的是上一件事。
    private(set) var notices: [String: String] = [:]

    private let answerer: any ApprovalAnswering

    /// 已经挂过听众没有。**不是给视图看的状态**，是一次性闸的存放处。
    /// 闸是永久的：全仓只有一个 `EventsStream` 实例，换实例的场景不存在；真出现时再加 detach。
    @ObservationIgnored private var attached = false

    /// 挂上的那一条流。**留着它是为了读 `clientId`** —— 应答要把它带上，而 id 只在流上。
    /// 不存的话每次应答都得从头再找一个入口，而那个入口不唯一。
    @ObservationIgnored private var sink: (any PendingEventSink)?

    init(answerer: any ApprovalAnswering) {
        self.answerer = answerer
    }

    /// 某个会话还挂着的卡，按到达顺序。
    func pending(in sessionId: String) -> [ApprovalTable.Entry] {
        table.pending(in: sessionId)
    }

    /// 当前全部待处理的只读拷贝 —— 首页跨会话汇总读这个，不另存一份。
    var pendingEntries: [ApprovalTable.Entry] { table.entries }

    func state(for identity: String) -> AnswerState? {
        states[identity]
    }

    func notice(for sessionId: String) -> String? {
        notices[sessionId]
    }

    /// 两处接线一次接完：待答调用的两条货物、源失效清空。两处各自能单独坏，坏了都不编译失败。
    /// **每一条 `ready` 都清空**（网关随后重放当前集合，两帧相邻，界面看不到中间态）⇒
    /// 表没有跨代状态。
    /// **只生效一次**：入口不唯一而注册本身不幂等；闸在发起注册的人身上，不在订阅面上。
    func attach(sink: any PendingEventSink) {
        guard !attached else { return }
        attached = true
        // 留住它：应答时要读 `clientId`（见 `answer`）。
        self.sink = sink
        sink.onApproval { [weak self] payload in self?.receive(payload) }
        // 撤回的解释在这里：`eventId` 是唯一的寻址信息。没有它删不掉任何东西 —— 留着这张卡
        // 比误删别人的强。
        sink.onCancel { [weak self] payload in
            guard let eventId = payload["eventId"]?.string, !eventId.isEmpty else {
                Log.warn(Log.Module.session, "dropped a cancel without an eventId")
                return
            }
            self?.cancel(eventId: eventId)
        }
        sink.onReady { [weak self] in self?.clear() }
    }

    /// 网关推来的一条待答调用。
    ///
    /// 载荷是上游 waterfall 的四个字段原样；卡上要显示的字段由表自己从 `request` 里取。
    func receive(_ payload: JSONValue) {
        table.absorb(payload)
        if let sessionId = payload["agentId"]?.string {
            // 新的一问来了，上一句说明（「已投递」/「已经不在了」）讲的是别的事。
            notices[sessionId] = nil
        }
        pruneStates()
    }

    /// 一条撤回：表里删掉它，它的应答状态一起清（状态字典里不该留看不见的旧值）。
    func cancel(eventId: String) {
        table.remove(eventId: eventId)
        states[eventId] = nil
    }

    /// 网关的上游没了：手里的项一条都答不了。之后由网关重投重建。
    func clear() {
        table.clear()
        states.removeAll()
        notices.removeAll()
    }

    /// 应答一张卡。守卫只看「有没有状态」—— 在途、未知、被拒的那一张都不再发第二次。
    func answer(_ entry: ApprovalTable.Entry, decision: ApprovalDecision) async {
        guard states[entry.eventId] == nil else { return }
        // 归属的键只有流能给。流还没就绪（或刚收起）时不发：这一发网关一定会拒，
        // 而「网关拒绝了」对用户说的是另一件事。卡留着 —— 等 `ready` 之后它还在表里。
        guard let clientId = sink?.clientId else {
            // 正文固定、动态值走字段（留痕纪律第一条）：这条日志要能按事件检索。
            Log.warn(Log.Module.session,
                     "approval-answer not sent: the events stream has no clientId yet",
                     ["request": entry.eventId])
            states[entry.eventId] = .unknown
            // 这一支也是一个出口：等待期间卡可能已被 `cancel` 撤掉，那就别留一条看不见的状态。
            pruneStates()
            return
        }
        // 发出之前就置位：写在回包之后的话，等待期间守卫是空的，连点两次会发两次。
        states[entry.eventId] = .sending
        // 收尾统一在这一处：**每个出口**都要清掉已不在表里的状态行 —— 漏掉的那个，
        // 下一张同身份的卡会因为「已经有状态」而按不动。
        defer { pruneStates() }
        do {
            try await answerer.answer(
                eventId: entry.eventId, decision: decision, clientId: clientId
            )
            // 上游先摘掉自己的投递再广播取消 —— 应答者收不到自己的收口帧，等就是永远等。
            settle(entry, notice: ApprovalStore.deliveredNote(decision: decision))
        } catch RpcClientError.refused(let failure)
            where failure.code == GatewayErrorCode.notOwner.rawValue {
            // 这条审批不是当前这条流的（换了连接、或它在另一台设备上）：同一处置 ——
            // 撤卡。网关在重连时会重发仍未答的问题，撤掉不会丢。
            settle(entry, notice: failure.readableDescription)
        } catch RpcClientError.refused(let failure) {
            // 服务端拒了这次投递，问题仍挂着 —— 卡留着并写明原因。
            states[entry.eventId] = .refused(failure.readableDescription)
        } catch {
            // 传输失败 ≠ 未生效：如实转「未知」，等上游结算。
            states[entry.eventId] = .unknown
        }
    }

    /// 结局已定：撤卡、写一句说明（只在它仍是自己那一张时才写 —— 等待期间可能已被
    /// `cancel` 撤掉）。
    private func settle(_ entry: ApprovalTable.Entry, notice: String) {
        table.remove(eventId: entry.eventId)
        guard states[entry.eventId] == .sending else { return }
        states[entry.eventId] = nil
        notices[entry.sessionId] = notice
    }

    /// 清掉已不在表里的状态行。
    private func pruneStates() {
        let live = Set(table.entries.map(\.eventId))
        states = states.filter { live.contains($0.key) }
    }
}
