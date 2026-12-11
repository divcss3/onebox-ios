import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// ClashViewModel 管 Clash 页的读取、轮询与五个操作，行为逐条对齐 Web 的 `ClashView.vue`。
@MainActor @Observable
public final class ClashViewModel {
    /// Kind 是页面上能做的五件事。
    public enum Kind: Sendable, Equatable { case mode, select, unpin, test, refresh }

    /// Action 是正在等服务器回应的那件事：同一刻只会有一件。
    public struct Action: Sendable, Equatable {
        public let kind: Kind
        /// group 是操作针对的代理组；切换模式与更新订阅不针对哪个组，为空。
        public let group: String
        /// node 在选节点时是那个节点，切换模式时是目标模式；其余为空。
        public let node: String
    }

    /// pollInterval 是两次读状态之间的间隔，与 Web 的 `POLL_MS` 一致。
    static let pollInterval: Duration = .seconds(3)

    /// state 是最近一次读到的状态；还没读到过是 nil。读状态失败时它留着上一次的。
    public private(set) var state: ClashState?
    /// failure 是读状态这件事本身失败的原因（网络断了、服务器 500）；Clash 连不上不算，那是 `state` 里的 `online == false`。
    public private(set) var failure: String?
    /// updatedAt 是最近一次读到状态的时刻。
    public private(set) var updatedAt: Date?
    /// rate 是用相邻两次累计流量算出的速率；还算不出来是 nil。
    private(set) var rate: ClashRate?
    public private(set) var action: Action?

    private let context: ToolContext
    private let api: any ClashAPI
    private let clock: any Clock<Duration>
    private let now: @MainActor () -> Date
    /// gate 让每次读取领一张票，只采用最新一次的结果：操作之后立刻重读，在它之前发出的那次慢响应不能把页面改回旧样子，
    /// 晚到的旧错误也不能盖住新的成功。
    private let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?
    /// lastTraffic 是上一次读到的累计流量，算速率用；读不到流量时清掉，免得隔着空档算出没有意义的平均值。
    @ObservationIgnored private var lastTraffic: ClashTraffic?

    public init(
        context: ToolContext, api: (any ClashAPI)? = nil, clock: any Clock<Duration> = ContinuousClock(),
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.context = context
        self.api = api ?? LiveClashAPI(client: context.api)
        self.clock = clock
        self.now = now
    }

    /// 页面被整个换掉（切换应用、退出登录）时视图模型随之释放，轮询要跟着停：
    /// 页面没有「离开」这回事可通知——根页面被二级页盖住时也会消失，那时轮询还得继续，所以停止不放在 `onDisappear` 里。
    isolated deinit {
        polling?.stop()
    }

    // MARK: 读到的东西怎么看

    /// live 是在线时的状态；连不上 Clash 时是 nil。
    public var live: ClashState? { state?.online == true ? state : nil }

    /// down 是连不上 Clash 时的状态（带原因与服务器的说明）；在线或还没读到时是 nil。
    public var down: ClashState? { state.flatMap { $0.online ? nil : $0 } }

    /// displayedMode 是模式分段控件该选中的值：切换的过程中按目标显示，服务器答应之前小圆点不该还停在旧的上面；
    /// 失败时操作结束，显示自然回到内核真实的模式。
    public var displayedMode: String {
        if let action, action.kind == .mode { return action.node }
        return state?.mode ?? ""
    }

    /// selectedMode 是 `displayedMode` 里页面认得的那一个；内核在不认识的模式里时是 nil，分段控件一个都不选。
    public var selectedMode: ClashMode? { ClashMode(rawValue: displayedMode) }

    /// isLocked 为真时页面上所有会改动数据的控件都不可点，免得几个操作交叉。
    public var isLocked: Bool { action != nil }

    public var isRefreshingSubscription: Bool { action?.kind == .refresh }

    /// group 按名字找一个代理组；Clash 连不上或组被去掉了返回 nil。
    public func group(named name: String) -> ClashGroup? {
        state?.groups.first { $0.name == name }
    }

    /// busyKind 是正在对这个组做的事（取消固定或测速）：对应的按钮转圈。
    public func busyKind(in group: String) -> Kind? {
        guard let action, action.group == group, action.kind == .unpin || action.kind == .test else { return nil }
        return action.kind
    }

    /// selecting 是正在这个组里选的节点：那一行转圈。别的组里有同名的节点不受影响。
    public func selecting(in group: String) -> String? {
        guard let action, action.kind == .select, action.group == group else { return nil }
        return action.node
    }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次，之后每三秒一次。页面出现时调；已经在轮询就什么也不做。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: Self.pollInterval, clock: clock) { [weak self] in
            await self?.fetchState()
        }
        polling = loop
        loop.start()
    }

    /// stop 撤掉轮询并让还在路上的结果作废。
    public func stop() {
        polling?.stop()
        polling = nil
        gate.invalidate()
    }

    /// pause 与 resume 对应应用进入后台与回到前台：后台不轮询，回来立刻补读一次。
    public func pause() { polling?.pause() }
    public func resume() { polling?.resume() }

    /// refresh 立刻读一次并等它读完：下拉刷新与「重试」都走它。
    /// 在轮询里读（并入已经在跑的那一次），好让下拉刷新被取消时不连带取消读取。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await fetchState()
        }
    }

    // MARK: 读取

    /// fetchState 读一次状态并记进来。失败时保留上一次的数据并记下原因，不把整页换成错误条：网络抖一下是常有的事。
    func fetchState() async {
        let ticket = gate.begin()
        let result: Result<ClashState, any Error>
        do {
            result = .success(try await api.state())
        } catch is CancellationError {
            return
        } catch {
            result = .failure(error)
        }
        // 被取消（离开页面）时请求会以各种错误收场，不能当成「刷新失败」。
        guard gate.isCurrent(ticket), !Task.isCancelled else { return }
        switch result {
        case .success(let next):
            state = next
            failure = nil
            updatedAt = now()
            if let traffic = next.traffic {
                rate = ClashRate.between(lastTraffic, traffic)
                lastTraffic = traffic
            } else {
                rate = nil
                lastTraffic = nil
            }
        case .failure(let error):
            failure = describeError(error)
        }
    }

    // MARK: 操作

    /// act 做一件会改动数据的事：同一刻只做一件，已经有一件在做就什么也不发（连点两下只发一个请求）。
    /// 成功提示 `work` 交回的话；失败由 `perform` 弹服务器的原话。无论成败都重读一次：页面上的列表可能已经过期，
    /// 测速全部超时时服务器回的是错误、失败却已记进各节点的历史；重读完才解锁。
    private func act(_ next: Action, _ work: () async throws -> String) async {
        guard action == nil else { return }
        action = next
        if let message = await context.perform(work) { context.toasts.success(message) }
        await fetchState()
        action = nil
    }

    /// changeMode 切换运行模式。页面不提供的模式、与正在用的相同的模式都不请求。
    public func changeMode(_ raw: String) async {
        guard let target = ClashMode(rawValue: raw), target.rawValue != state?.mode else { return }
        await act(Action(kind: .mode, group: "", node: target.rawValue)) {
            try await self.api.setMode(target)
            return ClashMessages.modeSwitched(target.label)
        }
    }

    /// select 在代理组里选节点；Fallback 与 URLTest 组里这是「钉住」。
    public func select(group: String, node: String) async {
        await act(Action(kind: .select, group: group, node: node)) {
            try await self.api.select(group: group, node: node)
            return ClashMessages.selected(node)
        }
    }

    /// unpin 取消钉住，让 Fallback 与 URLTest 组回到自动选择。
    public func unpin(group: String) async {
        await act(Action(kind: .unpin, group: group, node: "")) {
            try await self.api.unpin(group: group)
            return ClashMessages.unpinned(group)
        }
    }

    /// test 给组里所有成员测速；结果在重读之后的延迟里看到。
    public func test(group: String) async {
        await act(Action(kind: .test, group: group, node: "")) {
            let result = try await self.api.test(group: group)
            return ClashMessages.testDone(total: result.total, alive: result.alive)
        }
    }

    /// refreshSubscription 让服务器立刻拉一次订阅；拉不到时服务器会说明原因（地址没填、链接过期、内容不对……）。
    public func refreshSubscription() async {
        await act(Action(kind: .refresh, group: "", node: "")) {
            let result = try await self.api.refreshSubscription()
            return ClashMessages.subscriptionUpdated(nodes: result.nodes)
        }
    }
}
