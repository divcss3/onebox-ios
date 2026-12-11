import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// AgentListState 是会话列表的读取状态：第一次加载中、加载好了、加载失败（且没有旧内容可显示）。
public enum AgentListState: Equatable, Sendable {
    case loading
    case ready
    case failed(String)
}

/// AgentThreadListModel 管会话列表：每 10 秒读一次第一页，往下翻出来的更早的会话单独放着，刷新时不会丢。
/// 行为对齐 Web 的 `AgentView.vue` 与 `ThreadList.vue`：已经有内容在显示，读失败就沿用、不说，失败只在第一次加载时说；
/// 删除同一时刻只删一个。
@MainActor @Observable
public final class AgentThreadListModel {
    /// interval 是两次刷新的间隔：别处开着的页面、回复结束、自动命名都会让列表变。
    public static let interval: Duration = .seconds(10)

    public private(set) var state: AgentListState = .loading
    /// loadingMore 与 moreError 是往后翻一页的状态：失败写在「更早的会话」按钮下面，成功后清掉。
    public private(set) var loadingMore = false
    public private(set) var moreError = ""
    /// removingID 是删除请求在路上的会话；同一时刻只删一个。
    public private(set) var removingID: String?
    /// actionFailure 是最近一次改名或删除失败的原因（服务器的原话）。列表在弹层里，提示会被弹层挡住，所以写在列表自己上面。
    public private(set) var actionFailure: String?
    /// onChange 在会话变了（读到新的、翻出更早的、改名、删除、新建）之后被调用，页面据此重新判断当前对话用哪家服务商。
    @ObservationIgnored public var onChange: (@MainActor () -> Void)?

    private var firstPage: [AgentThread] = []
    private var firstCursor = ""
    private var olderPages: [AgentThread] = []
    private var olderCursor: String?
    /// removed 是在服务器上删掉了的会话编号：之后读到的列表里不再算它。删除之前发出的读取晚到、或服务器的读写有延迟，
    /// 都可能让刚删掉的会话在下一次刷新里又冒回来，列表上就会闪一下。编号不会复用，所以记到页面被换掉为止不会误伤。
    private var removed: Set<String> = []
    /// renamed 是刚改过名、而读到的列表还没认账的会话：编号对应新名字与还能容忍几次读到旧名字。
    /// 改名之前发出的读取晚到、或服务器的读写有延迟，都会让列表在下一次刷新里闪回旧名字；容忍的次数有限，
    /// 是为了别处又改了名的会话不会被一直压着。
    private var renamed: [String: PendingTitle] = [:]

    private struct PendingTitle {
        var title: String
        var staleReadsLeft: Int
    }

    /// staleReadsAllowed 是改名之后最多容忍几次读到旧名字：一次是晚到的读取，一次是服务器那边还没落定。
    static let staleReadsAllowed = 2

    private let api: any AgentThreadsAPI
    private let toasts: ToastCenter
    private let clock: any Clock<Duration>
    let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?

    public init(api: any AgentThreadsAPI, toasts: ToastCenter, clock: any Clock<Duration> = ContinuousClock()) {
        self.api = api
        self.toasts = toasts
        self.clock = clock
    }

    /// 页面被换掉时视图模型随之释放，轮询要跟着停。
    isolated deinit {
        polling?.stop()
    }

    /// threads 是列表：第一页，加上翻出来的更早的（第一页里已经有的不重复）。
    public var threads: [AgentThread] {
        let seen = Set(firstPage.map(\.id))
        return firstPage + olderPages.filter { !seen.contains($0.id) }
    }

    /// nextCursor 是下一页的位置：翻过的以最后一页给的为准，没翻过的取第一页给的；空串是没有更早的了。
    var nextCursor: String { olderCursor ?? firstCursor }
    public var hasMore: Bool { !nextCursor.isEmpty }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次，之后每 10 秒一次。已经在轮询就什么也不做。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: Self.interval, clock: clock) { [weak self] in
            await self?.load()
        }
        polling = loop
        loop.start()
    }

    public func stop() {
        polling?.stop()
        polling = nil
    }

    /// pause 与 resume 对应应用进入后台与回到前台：后台不轮询，回来立刻补读一次。
    public func pause() { polling?.pause() }
    public func resume() { polling?.resume() }

    /// refresh 立刻读一次并等它读完；已经有一次在跑就并入它。回复开始、结束时列表上的「运行中」与排序都会变，不必等下一轮。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    /// retry 是第一次加载失败之后的「重试」：先回到「加载中」，再读。
    public func retry() async {
        state = .loading
        await refresh()
    }

    // MARK: 读取

    /// load 读第一页。已经有内容在显示就沿用，失败只在第一次加载时说；晚于更新的一次发出的读取，结果直接丢掉。
    func load() async {
        let ticket = gate.begin()
        let page: AgentThreadList
        do {
            page = try await api.threads(before: nil)
        } catch {
            // 离开页面时请求会以各种错误收场，取消要在这里统一判断，不能只认 `CancellationError`。
            if Task.isCancelled || error is CancellationError { return }
            guard gate.isCurrent(ticket) else { return }
            if state != .ready { state = .failed(describeError(error)) }
            return
        }
        if Task.isCancelled { return }
        guard gate.isCurrent(ticket) else { return }
        firstPage = reconcile(page.threads.filter { !removed.contains($0.id) })
        firstCursor = page.nextCursor
        state = .ready
        onChange?()
    }

    /// reconcile 把还没被读到认账的改名叠回刚读到的第一页上：名字已经是新的就认账、不再叠；
    /// 还是旧的就沿用新名字，容忍的次数用完了才放手。
    private func reconcile(_ threads: [AgentThread]) -> [AgentThread] {
        guard !renamed.isEmpty else { return threads }
        return threads.map { thread in
            guard var pending = renamed[thread.id] else { return thread }
            if thread.title == pending.title {
                renamed[thread.id] = nil
                return thread
            }
            pending.staleReadsLeft -= 1
            renamed[thread.id] = pending.staleReadsLeft > 0 ? pending : nil
            var copy = thread
            copy.title = pending.title
            return copy
        }
    }

    /// loadMore 往后翻一页更早的会话；同一时刻只翻一页，没有更早的了就什么也不做。
    public func loadMore() async {
        guard !loadingMore, hasMore else { return }
        loadingMore = true
        moreError = ""
        defer { loadingMore = false }
        do {
            let page = try await api.threads(before: nextCursor)
            olderPages += page.threads.filter { !removed.contains($0.id) }
            olderCursor = page.nextCursor
            onChange?()
        } catch is CancellationError {
            return
        } catch {
            moreError = describeError(error)
        }
    }

    // MARK: 改动

    /// insert 把刚建好的会话放到最前面（它在服务器上已经存在，不必等下一轮刷新）。
    public func insert(_ thread: AgentThread) {
        firstPage = [thread] + firstPage.filter { $0.id != thread.id }
        olderPages.removeAll { $0.id == thread.id }
        onChange?()
    }

    /// forget 把一个会话从列表里去掉（已经在服务器上删了）。
    public func forget(_ id: String) {
        removed.insert(id)
        firstPage.removeAll { $0.id == id }
        olderPages.removeAll { $0.id == id }
        onChange?()
    }

    /// retitle 把一个会话的名字改成 `title`（已经在服务器上改了）。
    public func retitle(_ id: String, to title: String) {
        func retitled(_ list: [AgentThread]) -> [AgentThread] {
            list.map { thread in
                guard thread.id == id else { return thread }
                var copy = thread
                copy.title = title
                return copy
            }
        }
        renamed[id] = PendingTitle(title: title, staleReadsLeft: Self.staleReadsAllowed)
        firstPage = retitled(firstPage)
        olderPages = retitled(olderPages)
        onChange?()
    }

    /// remove 删除一个会话：成功返回 true。同一时刻只删一个；失败把服务器的原话留在 `actionFailure`，会话原地留着。
    /// 取消不是失败；被门禁挡下（`请先登录`）也不说：认证流程会接手。
    @discardableResult
    public func remove(_ id: String) async -> Bool {
        guard !id.isEmpty, removingID == nil else { return false }
        removingID = id
        actionFailure = nil
        defer { removingID = nil }
        do {
            try await api.remove(id: id)
        } catch is CancellationError {
            return false
        } catch  where isGateRefusal(error) {
            return false
        } catch {
            actionFailure = describeError(error)
            return false
        }
        forget(id)
        toasts.success(AgentMessages.deleted)
        return true
    }

    /// dismissFailure 清掉改名或删除失败的提示。
    public func dismissFailure() { actionFailure = nil }
}
