import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// AgentSessionModel 是一个会话在页面上的全部状态：快照、事件流、重连、发送与停止、往前翻页。逻辑逐条对应 Web 的 `useThreadSession.ts`。
///
/// 打开时先取快照（持久化的回合加上正在进行的事件）再接事件流，两者的衔接由服务器保证：
/// 流从快照里的 `epoch` 与 `seq` 之后接着发，断线重连时从最后收到的序号接着发；服务器说接不上了（`agent/reset`）就整个重来。
/// 事件先攒起来、隔一小会儿一起用到回合列表上，页面只重画变化的部分。
///
/// iOS 在应用进到后台后会掐断连接：`pause` 在进后台时放下连接，`resume` 回到前台时关流、重取快照、再接流，不指望旧的连接还活着。
/// 任何测试都不会向真实的 Codex 发消息。
@MainActor @Observable
public final class AgentSessionModel {
    /// Phase 是会话的加载状态：`failed` 是第一次打开就失败（页面显示「失败，可重试」），`gone` 是服务器说没有这个会话。
    public enum Phase: Equatable, Sendable {
        case idle
        case loading
        case ready
        case failed
        case gone
    }

    /// Link 是事件流的状态：还在连、连着、断了正在重连。
    public enum Link: Equatable, Sendable {
        case connecting
        case live
        case reconnecting
    }

    /// flushInterval 是一批事件攒多久再一起画：回复是一个字一个字来的，逐条画既浪费又闪。
    public static let flushInterval: Duration = .milliseconds(60)
    /// maxRetryMs 是重连等待的封顶毫秒数。
    static let maxRetryMs = 10_000

    /// backoff 是第 `attempt` 次连续失败之后等多久再重连：1、2、4、8 秒，之后封顶 10 秒。
    public static func backoff(attempt: Int) -> Duration {
        // 指数封在 4：再大也是封顶值，也不会移位溢出。
        .milliseconds(min(1000 << min(max(attempt - 1, 0), 4), maxRetryMs))
    }

    public private(set) var phase: Phase = .idle
    /// failure 是 `phase` 为 `failed` 或 `gone` 时的原因。
    public private(set) var failure = ""
    public private(set) var thread: AgentThread?
    public private(set) var turns: [AgentTurn] = []
    /// usage 是会话累计的用量，和各个回合（按回合 id）各自的；事件流里每来一条 `agent/usage` 就更新。
    public private(set) var usage = AgentUsage.none
    public private(set) var link: Link = .connecting
    /// codexUp 是 Codex 服务此刻连着没有（来自事件流里的通知；默认当作连着）。
    public private(set) var codexUp = true
    public private(set) var sending = false
    public private(set) var loadingOlder = false
    /// olderError 是取更早的回合失败的原因，成功后清空。
    public private(set) var olderError = ""
    private var olderCursor = ""

    /// running 说明此刻有没有回合在跑：有就不能再发。
    public var running: Bool { turns.contains { $0.status == .inProgress } }
    /// hasOlder 说明还有没翻出来的更早的回合。
    public var hasOlder: Bool { !olderCursor.isEmpty }

    @ObservationIgnored private let api: any AgentSessionAPI
    @ObservationIgnored private let stream: any AgentEventsAPI
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private let clock: any Clock<Duration>

    /// generation 每次打开、刷新、关闭都换一个编号：之前发出去的请求和连着的流，回来时认出自己过时了就什么都不做。
    @ObservationIgnored private var generation = 0
    /// opening 只在打开或关闭一个会话时才换：发消息、翻页的结果要看的是「还在不在这个会话里」，刷新快照不该让它们作废。
    @ObservationIgnored private var opening = 0
    @ObservationIgnored private var threadID = ""
    @ObservationIgnored private var epoch = ""
    @ObservationIgnored private var lastSeq = 0
    @ObservationIgnored private var attempts = 0
    @ObservationIgnored private var queue: [AgentStreamEvent] = []
    @ObservationIgnored private var suspended = false
    @ObservationIgnored private var fetchTask: Task<Void, Never>?
    @ObservationIgnored private var streamTask: Task<Void, Never>?
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored private var flushTask: Task<Void, Never>?

    public init(
        api: any AgentSessionAPI, stream: any AgentEventsAPI, toasts: ToastCenter,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.api = api
        self.stream = stream
        self.toasts = toasts
        self.clock = clock
    }

    /// 页面被换掉时视图模型随之释放，连接与计时要跟着停。
    isolated deinit {
        fetchTask?.cancel()
        streamTask?.cancel()
        retryTask?.cancel()
        flushTask?.cancel()
    }

    // MARK: 打开与关闭

    /// open 打开一个会话；之前开着的先放下。取到快照（或失败）后才返回，事件流在返回之后继续跑。
    public func open(_ id: String) async {
        stopEverything()
        opening += 1
        threadID = id
        epoch = ""
        lastSeq = 0
        attempts = 0
        suspended = false
        phase = .loading
        failure = ""
        thread = nil
        turns = []
        usage = .none
        olderCursor = ""
        loadingOlder = false
        olderError = ""
        sending = false
        codexUp = true
        link = .connecting
        await refresh().value
    }

    /// close 放下当前的会话：断开事件流、取消所有等待。
    public func close() {
        stopEverything()
        opening += 1
        threadID = ""
        suspended = false
        phase = .idle
        // 事件流断开之后再没有人会告诉我们 Codex 回来了；留着「断了」，写新会话的输入条就会一直被挡着。
        codexUp = true
    }

    /// pause 在应用进入后台时放下连接与等待：iOS 会在后台掐断连接，等它掐断再去重连只会白白退避。页面上的内容留着。
    public func pause() {
        guard phase == .ready || phase == .loading else { return }
        stopEverything()
        suspended = true
    }

    /// resume 回到前台时重来：关流（`pause` 已关）、重取快照、再接流。断开期间发生的事没人转给我们，只能回到快照。
    public func resume() {
        guard suspended, !threadID.isEmpty else { return }
        suspended = false
        link = .connecting
        refresh()
    }

    // MARK: 快照与事件流

    private func stopEverything() {
        generation += 1
        fetchTask?.cancel()
        fetchTask = nil
        streamTask?.cancel()
        streamTask = nil
        retryTask?.cancel()
        retryTask = nil
        flushTask?.cancel()
        flushTask = nil
        queue = []
    }

    /// refresh 取快照并接上事件流。第一次打开失败要让页面显示「失败，可重试」；已经有内容在显示时，失败就静静地重试。
    @discardableResult
    private func refresh() -> Task<Void, Never> {
        stopEverything()
        let own = generation
        let task = Task<Void, Never> { [weak self] in
            guard let self else { return }
            await fetch(own: own)
        }
        fetchTask = task
        return task
    }

    private func fetch(own: Int) async {
        do {
            let snapshot = try await api.thread(id: threadID)
            guard own == generation else { return }
            apply(snapshot)
            phase = .ready
            link = .connecting
            connect(own: own)
        } catch {
            guard own == generation, !isCancellation(error) else { return }
            if givenUp(error as? ApiError) { return }
            if phase == .loading {
                phase = .failed
                failure = describeError(error)
                return
            }
            link = .reconnecting
            retry(own: own, .snapshot)
        }
    }

    private func apply(_ snapshot: AgentSnapshot) {
        thread = snapshot.thread
        let fresh = AgentReducer.foldSnapshot(snapshot)
        let merged = Self.mergeReload(previous: turns, fresh: fresh)
        turns = merged.turns
        // 快照只带最新这一页回合的数字；往回翻出来的更早回合的数字留着。
        usage = AgentUsage(
            thread: snapshot.usage.thread, turns: usage.turns.merging(snapshot.usage.turns) { _, fresh in fresh })
        if !merged.kept { olderCursor = snapshot.nextCursor }
        epoch = snapshot.epoch
        lastSeq = snapshot.seq
        // 快照要向 Codex 恢复会话、读历史，拿得到就说明它此刻连着；「已连上」的广播往往早在这条流接上之前就发过了，等不到。
        codexUp = true
    }

    /// mergeReload 处理刷新快照时用户已经往回翻出来的更早的回合不能丢：新快照最早的那个回合在原来的列表里排第几，前面的就留着。
    /// `kept` 为真表示保留了更早的部分，这时翻页游标也该沿用原来的，因为它指向的是再往前。
    static func mergeReload(previous: [AgentTurn], fresh: [AgentTurn]) -> (turns: [AgentTurn], kept: Bool) {
        guard let first = fresh.first, let at = previous.firstIndex(where: { $0.id == first.id }), at > 0 else {
            return (fresh, false)
        }
        return (Array(previous[..<at]) + fresh, true)
    }

    private func connect(own: Int) {
        streamTask?.cancel()
        // 流在这里同步建好：连接用的是此刻的 `epoch` 与 `lastSeq`。
        let items = stream.events(id: threadID, epoch: epoch, after: lastSeq)
        streamTask = Task { [weak self] in
            do {
                for try await item in items {
                    // 每一轮才短暂地拿住自己：等下一条的时候不拿，页面被换掉时视图模型才放得掉。
                    guard let self, self.generation == own else { return }
                    self.receive(item)
                }
                self?.streamEnded(own: own, error: nil)
            } catch {
                self?.streamEnded(own: own, error: error)
            }
        }
    }

    private func receive(_ item: AgentStreamItem) {
        switch item {
        case .opened:
            link = .live
            attempts = 0
        case .event(let event):
            handle(event)
        }
    }

    private func streamEnded(own: Int, error: (any Error)?) {
        guard own == generation, !(error is CancellationError) else { return }
        if givenUp(error as? ApiError) { return }
        link = .reconnecting
        retry(own: own, .stream)
    }

    private enum Retry {
        case snapshot
        case stream
    }

    /// retry 过一阵再试一次；连续失败得越多等得越久，连上了（`opened`）才重新数。
    private func retry(own: Int, _ what: Retry) {
        attempts += 1
        retryTask?.cancel()
        let delay = Self.backoff(attempt: attempts)
        retryTask = Task { [weak self, clock] in
            do { try await clock.sleep(for: delay) } catch { return }
            guard let self, self.generation == own else { return }
            switch what {
            case .snapshot: self.refresh()
            case .stream: self.connect(own: own)
            }
        }
    }

    /// givenUp 说明这个失败不该再重试了：会话没了，或登录失效（整页会回到登录，这里重试只会白打服务器）。
    private func givenUp(_ error: ApiError?) -> Bool {
        guard let error else { return false }
        if error.status == 404 {
            phase = .gone
            failure = error.message
            return true
        }
        return error.status == 401
    }

    private func isCancellation(_ error: any Error) -> Bool {
        error is CancellationError || Task.isCancelled
    }

    // MARK: 事件

    private func handle(_ event: AgentStreamEvent) {
        switch event.method {
        case "agent/reset":
            refresh()
            return
        case "agent/connection":
            let up = event.params["connected"]?.boolValue == true
            codexUp = up
            // Codex 重新连上：断开期间的事件没人转给我们，只能回到快照。
            if up { refresh() }
            return
        default:
            break
        }
        // 序号为 0 的是不进缓冲的提示（上面两条），不算位置；其余的记下最大的，重连时从它之后接。
        if event.seq > lastSeq { lastSeq = event.seq }
        if event.method == "agent/usage" {
            // 带的是累计值，直接换上；回合列表用不到它，也就不进合并渲染的队列。
            takeUsage(event.params)
            return
        }
        enqueue(event)
    }

    private func takeUsage(_ params: JSONValue) {
        guard let update = AgentUsageEvent.parse(params) else { return }
        var turns = usage.turns
        turns[update.turnID] = update.turn
        usage = AgentUsage(thread: update.thread, turns: turns)
    }

    private func enqueue(_ event: AgentStreamEvent) {
        queue.append(event)
        guard flushTask == nil else { return }
        flushTask = Task { [weak self, clock] in
            do { try await clock.sleep(for: Self.flushInterval) } catch { return }
            self?.flush()
        }
    }

    /// flush 把攒下的事件一起用到回合列表上。
    private func flush() {
        flushTask?.cancel()
        flushTask = nil
        guard !queue.isEmpty else { return }
        let batch = queue
        queue = []
        turns = AgentReducer.applyEvents(turns, batch)
    }

    // MARK: 发送、停止、翻页、改名

    /// send 发一条消息；成功（服务器收下了）返回 true。回合在跑或上一条还在发时不发，也返回 false。
    /// 失败时服务器的原话（「没连上 Codex 服务」「上一条还没回复完」）弹成提示，调用方只需保住输入框里的内容。
    /// `allowWrite` 为真才让这个回合修改文件，不给就是只读。
    public func send(_ text: String, allowWrite: Bool = false) async -> Bool {
        guard !threadID.isEmpty, !sending, !running else { return false }
        let own = opening
        let id = threadID
        sending = true
        defer { if own == opening { sending = false } }
        do {
            let started = try await api.startTurn(id: id, text: text, allowWrite: allowWrite)
            guard own == opening else { return true }
            // 服务器的第一条事件通常比这个回复还早到；没到的话先放一个，事件来了会按同一个编号把它换掉。
            flush()
            if !turns.contains(where: { $0.id == started.turnID }) {
                turns.append(Self.optimisticTurn(id: started.turnID, text: text))
            }
            return true
        } catch {
            report(error)
            return false
        }
    }

    private static func optimisticTurn(id: String, text: String) -> AgentTurn {
        AgentTurn(id: id, status: .inProgress, items: [.userMessage(id: "local-\(id)", text: text)])
    }

    /// interrupt 停止正在进行的回合。回合真正停下来的消息会走事件流；失败时服务器的原话弹成提示。
    public func interrupt() async {
        guard !threadID.isEmpty else { return }
        do {
            try await api.interrupt(id: threadID)
        } catch {
            report(error)
        }
    }

    /// loadOlder 往前翻一页更早的回合，放在已有的前面。同一时刻只翻一页，失败了留着同一个游标可以再试。
    public func loadOlder() async {
        guard !olderCursor.isEmpty, !loadingOlder, !threadID.isEmpty else { return }
        let own = opening
        loadingOlder = true
        olderError = ""
        defer { if own == opening { loadingOlder = false } }
        do {
            let page = try await api.turns(id: threadID, cursor: olderCursor)
            guard own == opening else { return }
            let known = Set(turns.map(\.id))
            turns = page.turns.compactMap(AgentReducer.normalizeTurn).filter { !known.contains($0.id) } + turns
            // 页里的数字是取页那一刻读的，可能比事件流刚推来的旧：已有的不能被它盖掉；会话合计也不动它。
            usage = AgentUsage(
                thread: usage.thread, turns: page.usage.turns.merging(usage.turns) { _, existing in existing })
            olderCursor = page.nextCursor
        } catch {
            if own == opening, !isCancellation(error) { olderError = describeError(error) }
        }
    }

    /// retitle 让正在看的这个会话显示新名字（服务器已经改好，不重新取快照）。
    public func retitle(_ title: String) {
        thread?.title = title
    }

    private func report(_ error: any Error) {
        // 取消不是失败；被门禁挡下（`请先登录`）也不说：认证流程会接手。
        if isCancellation(error) || isGateRefusal(error) { return }
        toasts.error(describeError(error))
    }
}
