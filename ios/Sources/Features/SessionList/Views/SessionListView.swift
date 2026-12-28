import SwiftUI

/// 会话列表 —— **全应用的首屏**。取数与「显示哪些」在 `SessionListState`；本文件只画，
/// 加四个触发点（进屏首载、下拉、回前台、组网就绪）—— 那是平台事件与用户手势。
/// **它永远是根**：前置条件不满足时不换屏，只在顶部给一条提示。
struct SessionListView: View {
    let list: SessionListState
    /// `phase` 驱动「就绪即首载」，`meshPath` 给底部那条状态带。
    let store: MeshStore
    /// App 级的失效标志：与详情读的是同一个，两屏一起收。
    let loginExpired: LoginExpiredFlag
    /// 两个 App 级待处理表：首屏只读它们的当前值来做「等你处理」。
    let approvals: ApprovalStore
    let questions: QuestionStore

    /// 回前台立即刷新：App 生命周期与列表域的连接点。
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 目录浏览器开着吗。**这是视图的本地值**：它只管「这一层皮在不在」，
    /// 浏览到哪、能不能建归状态层。
    @State private var isBrowsingWorkspace = false
    /// 正等着确认删除的那一组。`nil` 表示没有框开着 —— 它同时也是 `confirmationDialog`
    /// 的呈现条件，所以不另设一个布尔。
    @State private var pendingDeletion: PendingDeletion?

    var body: some View {
        pairedList
    }

    /// 打开「新建工作空间」的目录浏览器，从宿主的 home 开始。
    private func startBrowsingWorkspace() {
        list.beginWorkspaceCreation()
        isBrowsingWorkspace = true
        Task { await list.browseDirectory(nil) }
    }

    /// 进一层（或上翻一格）：路径来自宿主给的那一行，视图不拼。
    private func browse(_ path: String) {
        Task { await list.browseDirectory(path) }
    }

    /// 把当前这一层注册成工作空间。判定在状态层，这里只发起 —— 视图不接结果。
    private func submitCurrentDirectory() {
        guard let path = list.directoryListing?.path else { return }
        Task { await list.createWorkspace(path: path) }
    }

    private func closeBrowsing() {
        isBrowsingWorkspace = false
    }

    /// 这一次提交已经有结论（建好了 / 已经有了）—— 收口按钮该说「完成」。
    ///
    /// 失败时仍是「创建」：那是重新试一次，不是收口。
    private var hasOutcome: Bool {
        switch list.workspaceCreation {
        case .some(.created), .some(.alreadyExists): return true
        default: return false
        }
    }

    /// 创建结果，说人话。
    private func text(of creation: WorkspaceCreation) -> String {
        switch creation {
        case .created: return "建好了。关掉这里就能在列表里看到它。"
        case .alreadyExists: return "这个工作空间已经有了，不用再建一次。"
        case .failed(let reason): return reason
        }
    }

    /// 「新建工作空间」的目录浏览器。
    ///
    /// 面包屑 + 子目录列表，每一行的 `path` 都是宿主给的绝对路径 —— 客户端只回声，
    /// **不拼路径段**。选中的那一层就是新工作空间的目录；`title` 由宿主从路径取。
    private var workspaceBrowserSheet: some View {
        NavigationStack {
            List {
                if let listing = list.directoryListing {
                    Section("位置") {
                        ForEach(listing.crumbs, id: \.path) { crumb in
                            Button {
                                browse(crumb.path)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "folder")
                                    Text(crumb.name)
                                    Spacer()
                                    if crumb.path == listing.path {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.tint)
                                    }
                                }
                            }
                            .disabled(crumb.path == listing.path)
                        }
                    }

                    Section {
                        if listing.entries.isEmpty {
                            Text("这一层没有子目录。")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(listing.entries, id: \.path) { entry in
                                Button {
                                    browse(entry.path)
                                } label: {
                                    HStack {
                                        Image(systemName: entry.hidden ? "folder.badge.questionmark" : "folder")
                                        Text(entry.name)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                            }
                        }
                    } header: {
                        Text("子目录")
                    } footer: {
                        // 结果与失败先说：截断只是「这一层没列全」，不该把「建失败」盖掉。
                        if let creation = list.workspaceCreation {
                            Text(text(of: creation))
                        } else if let failure = list.browseFailure {
                            Text(failure).foregroundStyle(.red)
                        } else if listing.truncated {
                            Text("这一层的子目录太多，只列出了前面一部分。")
                        } else {
                            Text("在这个目录下新建工作空间：\(listing.path)")
                        }
                    }
                } else if let failure = list.browseFailure {
                    Text(failure).foregroundStyle(.red)
                } else {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("正在读取 Mac 上的目录…")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("新建工作空间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(hasOutcome ? "关闭" : "取消") { closeBrowsing() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if hasOutcome {
                        // 建好了就得有一个**语义正确**的收口动作。只留「取消」的话，
                        // 用户对着一次成功会被要求点一个写着「放弃」的按钮。
                        Button("完成") { closeBrowsing() }
                    } else {
                        Button("在这里新建") { submitCurrentDirectory() }
                            .disabled(list.directoryListing == nil || list.isCreatingWorkspace)
                    }
                }
            }
        }
    }

    /// 这一屏的分组。每次渲染现算：行与组清单是两份事实，缓存分组会多出两份真相
    /// （行变了要重算、清单变了要重算，漏一处的症状是某个会话停在旧组里）。
    private var groups: [SessionGroup] {
        SessionGrouping.groups(rows: list.rows, workspaces: list.workspaces, owners: list.owners)
    }

    /// 组标题。未分组的组由界面给文案（判定层不放用户可见的中文）。
    private func title(of group: SessionGroup) -> String {
        if group.isUngrouped { return "未分组" }
        let title = group.title ?? ""
        return title.isEmpty ? "（未命名工作空间）" : title
    }

    /// 底部那条状态带。`nil` = 没什么要说，整条不出现（直连且没出错时的常态）。
    ///
    /// 判定在 `ConnectionStatusBarModel.make`：这里只把两个来源交进去 ——
    /// 路径来自组网，失败来自列表自己的上一次读取。
    private var statusBar: ConnectionStatusBarModel? {
        ConnectionStatusBarModel.make(carrier: store.meshPath, failure: list.failureText)
    }

    /// 确认框的标题：点的是哪一组就点它的名。
    private var deletionTitle: String {
        pendingDeletion.map { WorkspaceDeletionText.title(for: $0.title) } ?? ""
    }

    /// 确认框的呈现条件。用 `pendingDeletion` 反推而不是另设一个布尔：
    /// 两个状态描述同一件事，就一定会有一刻它们不一致。
    private var deletionIsPresented: Binding<Bool> {
        Binding(get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } })
    }

    /// 两个 store 的当前值 + 当前 rows 的纯派生；不落 `@State`，也不写回任何 store。
    private var attention: SessionAttentionSummary {
        SessionAttentionSummary.make(
            approvals: approvals.pendingEntries,
            questions: questions.pendingEntries,
            rows: list.rows
        )
    }

    private var overviewSummary: String? {
        SessionOverviewText.summary(
            running: list.rows.filter { $0.running }.count,
            pending: attention.count
        )
    }

    private func setExpanded(_ groupId: String) {
        if reduceMotion {
            list.toggleExpansion(groupId)
        } else {
            withAnimation(.snappy) { list.toggleExpansion(groupId) }
        }
    }

    @ViewBuilder
    private var listNotices: some View {
        // 前置不满足时那条提示：中性，说的是「现在缺什么」—— 原文来自服务端那次失败。
        // 它不是错误面，因为用户没有做错任何事。
        if case .blocked(let reason) = list.outcome {
            Label(reason, systemImage: "antenna.radiowaves.left.and.right")
                .appFont(AppTheme.Typography.body)
                .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .cardSurface(cornerRadius: AppTheme.Radius.card)
        } else if let failure = list.failureText {
            FailureBanner(text: failure, tone: .danger)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .cardSurface(cornerRadius: AppTheme.Radius.card)
        }

        // 账号过期：**停在列表时也要说**。从前这条只在详情页里画，用户在列表上
        // 什么都看不到，要等到点进某个会话才知道 —— 而那时每一次请求都已经被拒了。
        if loginExpired.isShowing {
            HStack(alignment: .top, spacing: 8) {
                FailureBanner(text: HostText.loginExpired, tone: .danger)
                Spacer(minLength: 0)
                Button("知道了") { loginExpired.dismiss() }
                    .font(.footnote)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .buttonStyle(.borderless)
            }
            .padding(14)
            .cardSurface(cornerRadius: AppTheme.Radius.card)
        }
    }

    private var attentionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(SessionOverviewText.waitingTitle)
                    .appFont(AppTheme.Typography.title)
                    .foregroundStyle(AppTheme.Palette.ink.color)
                Text("\(attention.count)")
                    .appFont(AppTheme.Typography.label)
                    .foregroundStyle(AppTheme.Palette.attention.color)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(AppTheme.Palette.attentionSurface.color, in: Capsule())
                Spacer(minLength: 0)
            }

            ForEach(attention.items) { item in
                NavigationLink(value: Destination.session(sessionId: item.sessionId,
                                                          title: item.sessionTitle)) {
                    SessionAttentionCard(item: item)
                }
                .buttonStyle(CardPressButtonStyle())
            }
        }
    }

    private var workspaceSectionHeader: some View {
        HStack(spacing: 12) {
            Text(SessionOverviewText.workspaceTitle)
                .appFont(AppTheme.Typography.title)
                .foregroundStyle(AppTheme.Palette.ink.color)
            Spacer(minLength: 8)
            Button {
                startBrowsingWorkspace()
            } label: {
                Text(SessionOverviewText.newWorkspaceAction)
                    .appFont(AppTheme.Typography.label)
                    .foregroundStyle(AppTheme.Palette.infoText.color)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(list.isCreatingWorkspace)
            .accessibilityLabel(SessionOverviewText.newWorkspaceAccessibility)
        }
    }

    private var emptyWorkspaceCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "folder")
                .font(.title2)
                .foregroundStyle(AppTheme.Palette.infoText.color)
            Text(SessionOverviewText.emptyTitle)
                .appFont(AppTheme.Typography.title)
                .foregroundStyle(AppTheme.Palette.ink.color)
            Text(SessionOverviewText.emptyDetail)
                .appFont(AppTheme.Typography.body)
                .foregroundStyle(AppTheme.Palette.inkSecondary.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .cardSurface(cornerRadius: AppTheme.Radius.card)
    }

    private var pairedList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                listNotices

                if let overviewSummary {
                    Text(overviewSummary)
                        .appFont(AppTheme.Typography.label)
                        .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                        .padding(.horizontal, 2)
                }

                if !attention.isEmpty {
                    attentionSection
                }

                // 零组时这里也在：旧 toolbar 的新建入口已撤掉，用户仍可从这一行进入目录浏览器。
                workspaceSectionHeader

                if groups.isEmpty {
                    if list.isLoading {
                        ProgressView("正在读 Mac 上的会话…")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 28)
                    } else if list.failureText == nil && list.blockedReason == nil {
                        emptyWorkspaceCard
                    }
                } else {
                    ForEach(groups) { group in
                        let expanded = list.isExpanded(group.id)
                        SessionListWorkspaceCard(
                            group: group,
                            title: title(of: group),
                            isExpanded: expanded,
                            isBusy: list.isCreating || list.isDeletingWorkspace,
                            onToggle: { setExpanded(group.id) },
                            onCreate: { Task { await list.createSession(in: group.id) } },
                            onDelete: {
                                pendingDeletion = PendingDeletion(
                                    id: group.id,
                                    title: title(of: group),
                                    sessionCount: group.rows.count
                                )
                            }
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(AppBackground())
        .navigationTitle("会话")
        .sheet(isPresented: $isBrowsingWorkspace) { workspaceBrowserSheet }
        .confirmationDialog(deletionTitle,
                            isPresented: deletionIsPresented,
                            titleVisibility: .visible,
                            presenting: pendingDeletion) { target in
            // 破坏性动作在前，取消在后 —— 系统会给 destructive 那一项红色。
            Button("删除", role: .destructive) {
                let workspaceId = target.id
                pendingDeletion = nil
                Task { await list.deleteWorkspace(workspaceId) }
            }
            Button("取消", role: .cancel) { pendingDeletion = nil }
        } message: { target in
            // 这三件事必须说：用户看到「删除」两个字，默认理解是「项目没了」。
            Text(WorkspaceDeletionText.message(sessionCount: target.sessionCount))
        }
        .refreshable { await list.reload() }
        // 状态带贴在底边而不是进滚动的页脚：页脚跟着内容滚，用户往回翻时正好看不见，
        // 而「现在断没断」恰恰是那时候最需要知道的。
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let statusBar {
                ConnectionStatusBar(model: statusBar) {
                    Task { await list.reload() }
                }
            }
        }
        // 进屏首载。事件订阅不在这里：那是造这个 state 的装配段接的线（见
        // `SessionListAssembler`）。本屏只负责「什么时候取」——那是手势与平台事件。
        .task { await list.reload() }
        // 组网就绪即首载：启动窗口内的请求会 fail-fast（隧道产物还不存在），
        // 就绪那一刻补一发，用户不必手动下拉。reload 幂等，重复触发无害。
        .onChange(of: store.phase) { _, phase in
            guard case .ready = phase else { return }
            Task { await list.reload() }
        }
        // 回前台立即刷新 —— 上游「恢复立即试」在列表域的对应。失败时旧列表照常保留。
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await list.reload() }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // 设置是唯一常驻入口：组网与身份两条都在里面。**它永远在** ——
                // 前置条件不满足时，用户要修的东西就在那里。
                NavigationLink(value: Destination.settings) {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("设置")
            }
        }
    }
}

/// 正等着确认删除的那一组。
///
/// 会话数在按下删除菜单那一刻就定下来了：确认框里那句「里面的 N 个会话会移到未分组」
/// 说的是**用户看到的那个数**，而在框开着的时候列表可能已经变了 —— 显示一个在他点开框之后
/// 才变过的数只会让他怀疑自己看错了。
private struct PendingDeletion {
    let id: String
    let title: String
    let sessionCount: Int
}

/// 一条等待项：状态、会话、来源与查看入口。卡本身是 NavigationLink 的 label；
/// 批准 / 回答仍回到有上下文的会话里。
private struct SessionAttentionCard: View {
    let item: SessionAttentionItem

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatusCapsule(SessionOverviewText.status(for: item.kind),
                          systemImage: systemImage,
                          tone: .attention)
            Text(SessionOverviewText.title(for: item))
                .appFont(AppTheme.Typography.title)
                .foregroundStyle(AppTheme.Palette.ink.color)
                .multilineTextAlignment(.leading)
            Text(SessionOverviewText.detail(for: item.kind))
                .font(.subheadline)
                .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 5 : 2)
                .multilineTextAlignment(.leading)
            HStack(spacing: 4) {
                Text(SessionOverviewText.action(for: item.kind))
                    .appFont(AppTheme.Typography.label)
                    .foregroundStyle(AppTheme.Palette.attention.color)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.Palette.attention.color)
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .background(AppTheme.Palette.attentionSurface.color,
                    in: RoundedRectangle(cornerRadius: AppTheme.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AppTheme.Radius.card, style: .continuous)
                .strokeBorder(AppTheme.Palette.attentionBorder.color, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(SessionOverviewText.title(for: item)
                            + "，" + SessionOverviewText.status(for: item.kind)
                            + "，" + SessionOverviewText.detail(for: item.kind)
                            + "，" + SessionOverviewText.action(for: item.kind))
    }

    private var systemImage: String {
        switch item.kind {
        case .approval: "hand.raised.fill"
        case .question: "questionmark.bubble.fill"
        }
    }
}

/// 整组一张卡：组头与展开的行同住一张 surface；不画行时卡只剩组头。
private struct SessionListWorkspaceCard: View {
    let group: SessionGroup
    let title: String
    let isExpanded: Bool
    let isBusy: Bool
    let onToggle: () -> Void
    let onCreate: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            GroupHeaderRow(title: title,
                           count: group.rows.count,
                           isExpanded: isExpanded,
                           isRunning: group.hasRunning,
                           isUngrouped: group.isUngrouped,
                           isBusy: isBusy,
                           onToggle: onToggle,
                           onCreate: onCreate,
                           onDelete: onDelete)

            if isExpanded {
                Rectangle()
                    .fill(AppTheme.Palette.contentBorder.color)
                    .frame(height: 1)
                    .padding(.horizontal, 14)

                ForEach(Array(group.rows.enumerated()), id: \.element.id) { index, row in
                    NavigationLink(value: Destination.session(sessionId: row.id, title: row.title)) {
                        SessionListRow(row: row)
                    }
                    .buttonStyle(CardPressButtonStyle())

                    if index < group.rows.count - 1 {
                        Rectangle()
                            .fill(AppTheme.Palette.contentBorder.color)
                            .frame(height: 1)
                            .padding(.horizontal, 16)
                    }
                }
            }
        }
        .cardSurface(cornerRadius: AppTheme.Radius.card)
    }
}

/// 一组的标题行：左侧整块是折叠开关，右侧那两个动作只在展开时出现。
///
/// 折叠开关做成一个 `Button` 包住「箭头 + 标题 + 计数」，而不是给整行挂 `onTapGesture`：
/// 后者会与右侧的「+」抢手势，而误触的代价是「想建会话，结果把组收起来了」。
private struct GroupHeaderRow: View {
    let title: String
    let count: Int
    let isExpanded: Bool
    let isRunning: Bool
    let isUngrouped: Bool
    let isBusy: Bool
    let onToggle: () -> Void
    let onCreate: () -> Void
    let onDelete: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onToggle) {
                HStack(spacing: 7) {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.Palette.inkTertiary.color)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))

                    Text(title)
                        .font(.headline)
                        .foregroundStyle(AppTheme.Palette.ink.color)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)

                    Text("\(count)")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.Palette.inkSecondary.color)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(AppTheme.Palette.surface.color, in: Capsule())

                    if isRunning {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(AppTheme.Palette.infoText.color)
                                .frame(width: 6, height: 6)
                            Text("进行中")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(AppTheme.Palette.infoText.color)
                        }
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(spokenLabel)
            .layoutPriority(1)

            Spacer(minLength: 8)

            if isExpanded && !isUngrouped {
                Button(action: onCreate) {
                    Image(systemName: "plus")
                        .font(.body.weight(.medium))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .disabled(isBusy)
                .accessibilityLabel("在「\(title)」里新建会话")

                // 删除收在菜单里：它是破坏性的，多一层「点进去才看得到」是好事。
                Menu {
                    Button("删除工作空间", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.medium))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(isBusy)
                .accessibilityLabel("「\(title)」的更多操作")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 6)
    }

    private var spokenLabel: String {
        return "\(title)，\(count) 个会话，\(isExpanded ? "已展开" : "已折叠")"
            + (isRunning ? "，有会话进行中" : "")
    }
}

/// 列表里的一行会话：主标题 + 右侧运行状态或相对时间。
private struct SessionListRow: View {
    let row: SessionRow

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 8) {
            if row.running {
                Circle()
                    .fill(AppTheme.Palette.infoText.color)
                    .frame(width: 6, height: 6)
            }

            Text(row.title ?? "（无标题）")
                .font(.callout)
                .foregroundStyle(AppTheme.Palette.ink.color)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)

            Spacer(minLength: 8)

            if row.running {
                HStack(spacing: 4) {
                    Circle()
                        .fill(AppTheme.Palette.infoText.color)
                        .frame(width: 6, height: 6)
                    Text("进行中")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.Palette.infoText.color)
                }
            } else {
                Text(relativeTime(row.updatedAt))
                    .font(.footnote)
                    .foregroundStyle(AppTheme.Palette.inkTertiary.color)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spokenText)
    }

    private var spokenText: String {
        let title = row.title ?? "无标题会话"
        let when = "最后发言于\(relativeTime(row.updatedAt))"
        return row.running ? "\(title)，进行中，\(when)" : "\(title)，\(when)"
    }
}
