import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// AgentPageModel 是 Agent 页的总管：把 Codex 状态、会话列表与正在看的那个会话拼在一起，记着正在看哪个会话、
/// 「允许修改文件」开没开。逻辑对应 Web 的 `AgentView.vue`。
///
/// 权限只存在页面里、不落到磁盘：它不该悄悄跟到下一次打开；它管的是之后每条消息发出时的状态，不是整个会话。
@MainActor @Observable
public final class AgentPageModel {
    public let status: AgentStatusModel
    public let list: AgentThreadListModel
    /// session 是正在看的那个会话（快照、事件流、发送与停止）；写新会话时它是空闲的。
    public let session: AgentSessionModel
    /// composer 是输入条：草稿放在页面里，切换会话或发送失败时写好的字都留着。
    public let composer = AgentComposerModel()

    /// selectedID 是正在看的会话；nil 是在写新会话。
    public private(set) var selectedID: String?

    /// allowWrite 是「允许修改文件」：关着时服务器让 Codex 在只读沙箱里跑，模型想改东西也改不了。
    public var allowWrite = false

    /// opened 是打开会话时读到的那个会话；会话不在已加载的几页里时（比如很老的会话）靠它认出标题。
    /// 它取自 `session`，而且必须正是正在看的这一个：上一个会话留下的不能拿来认当前这个。
    public var opened: AgentThread? {
        guard let selectedID, session.thread?.id == selectedID else { return nil }
        return session.thread
    }

    /// threadUsage 是正在看的会话累计的用量；还没有会话或还没加载好时为 nil。
    /// 同样要认会话号：刚点开另一个会话、它的快照还没回来时，会话模型里留着的还是上一个的用量。
    public var threadUsage: AgentUsageTotals? {
        opened != nil && session.phase == .ready ? session.usage.thread : nil
    }

    private let threadsAPI: any AgentThreadsAPI
    private let toasts: ToastCenter
    /// openTask 是最近一次「打开会话」；换会话、回到写新会话时放下。
    @ObservationIgnored private var openTask: Task<Void, Never>?
    /// creating 说明正在建新会话：等服务器回答之前再点一次发送，不能建出两个会话。
    private var creating = false

    public init(
        api: any AgentStatusAPI & AgentThreadsAPI, session: AgentSessionModel, toasts: ToastCenter,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        threadsAPI = api
        self.session = session
        self.toasts = toasts
        status = AgentStatusModel(api: api, clock: clock)
        list = AgentThreadListModel(api: api, toasts: toasts, clock: clock)
    }

    /// 页面被换掉时视图模型随之释放，正在打开的会话也不必再等。
    isolated deinit {
        openTask?.cancel()
    }

    // MARK: 选哪个会话

    /// select 去看一个已有的会话，并开始打开它；打开在后台进行，页面看 `session` 的状态。
    public func select(_ id: String) {
        guard selectedID != id else { return }
        selectedID = id
        openSelected()
    }

    /// reopen 是对话区「重试」：重新打开正在看的会话。
    public func reopen() {
        guard selectedID != nil else { return }
        openSelected()
    }

    private func openSelected() {
        guard let id = selectedID else { return }
        openTask?.cancel()
        openTask = Task { [weak self] in
            // 连着点了几个会话时，前几个还没开始就被放下了，不必为它们发请求。
            guard let self, !Task.isCancelled else { return }
            await session.open(id)
        }
    }

    /// settleOpening 等最近一次打开会话结束（取到快照或失败）。测试用：页面上看的是 `session` 的状态。
    func settleOpening() async {
        await openTask?.value
    }

    /// startNew 回到写新会话：正在看的会话放下，事件流断开。
    public func startNew() {
        guard selectedID != nil else { return }
        selectedID = nil
        openTask?.cancel()
        openTask = nil
        session.close()
    }

    /// title 是对话头上的名字：新会话、或会话的名字。列表隔几秒就刷新，别处改了名字它先知道；
    /// 会话不在已加载的几页里时用打开时取到的名字。
    public var title: String {
        guard let selectedID else { return AgentMessages.newThread }
        if let listed = list.threads.first(where: { $0.id == selectedID }) {
            return AgentPresentation.title(of: listed)
        }
        if let opened, opened.id == selectedID { return AgentPresentation.title(of: opened) }
        return AgentMessages.threadsTitle
    }

    // MARK: 用量

    /// showsUsage 说明要不要摆用量那一行：有本会话的用量才摆。
    public var showsUsage: Bool { threadUsage != nil }

    var usageSummary: AgentUsageSummary {
        AgentPresentation.summary(usage: threadUsage)
    }

    // MARK: 轮询

    /// start 开始读状态与会话列表；已经开始就什么也不做。
    public func start() {
        status.start()
        list.start()
    }

    /// pause 与 resume 对应应用进入后台与回到前台：后台不轮询，回来立刻补读一次。
    public func pause() {
        status.pause()
        list.pause()
        session.pause()
    }

    public func resume() {
        status.resume()
        list.resume()
        session.resume()
    }

    /// refresh 把样都立刻读一遍并等读完：下拉刷新与「重新检查」走它。
    public func refresh() async {
        async let statuses: Void = status.refresh()
        async let lists: Void = list.refresh()
        _ = await (statuses, lists)
    }

    // MARK: 会话的改名与删除

    /// remove 删除一个会话。只有删掉的正是正在看的这个才回到写新会话；在列表里删别的会话，不该把人从对话里拽出来。
    @discardableResult
    public func remove(_ id: String) async -> Bool {
        let removed = await list.remove(id)
        if removed, selectedID == id { startNew() }
        return removed
    }

    // MARK: 发消息

    /// blockedReason 是暂时不能发消息的原因，写在输入框上面；空串是能发。Codex 服务没连上（状态里明说没连上，或正在看的会话
    /// 事件流里说它断了）时不能发。
    public var blockedReason: String {
        if status.status?.connected == false || !session.codexUp { return AgentMessages.codexDownBlocked }
        return ""
    }

    /// submit 发出输入框里的消息：写新会话时先建会话再进去看，看已有会话时发给它。服务器收下了才返回 true；
    /// 失败返回 false，服务器的原话已经弹成提示，调用方只要保住输入框里的字。
    public func submit(_ text: String) async -> Bool {
        guard selectedID != nil else { return await create(text) }
        return await session.send(text, allowWrite: allowWrite)
    }

    private func create(_ text: String) async -> Bool {
        guard !creating else { return false }
        creating = true
        defer { creating = false }
        do {
            let created = try await threadsAPI.createThread(text: text, allowWrite: allowWrite)
            list.insert(created.thread)
            select(created.thread.id)
            return true
        } catch {
            // 取消不是失败；被门禁挡下（`请先登录`）也不说：认证流程会接手。
            if Task.isCancelled || error is CancellationError || isGateRefusal(error) { return false }
            toasts.error(describeError(error))
            return false
        }
    }

    /// stop 让正在跑的回合停下。
    public func stop() async {
        await session.interrupt()
    }

    /// runningChanged 在回合开始或结束时调用：列表上的「运行中」与排序都变了，不必等下一轮刷新。
    public func runningChanged(to running: Bool) async {
        _ = running
        await list.refresh()
    }

    /// makeRenameModel 造一个「重命名」弹层的状态；保存成功后列表与对话头上的名字随之更新。
    public func makeRenameModel(for thread: AgentThread) -> AgentRenameModel {
        AgentRenameModel(thread: thread, api: threadsAPI, toasts: toasts) { [weak self] renamed in
            guard let self else { return }
            list.retitle(renamed.id, to: renamed.title)
            if selectedID == renamed.id { session.retitle(renamed.title) }
        }
    }
}
