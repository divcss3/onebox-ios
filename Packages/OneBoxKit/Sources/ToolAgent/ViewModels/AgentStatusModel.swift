import Foundation
import Observation
import OneBoxCore

/// AgentStatusModel 管 Codex 服务的状态：读 `GET /api/agent/status`，平时 15 秒一次，没连上时 5 秒一次，好尽快发现它回来了。
/// 行为对齐 Web 的 `AgentView.vue`：读不到就沿用上一次的，横幅只在明确知道「没连上」时出现，一次网络抖动不该吓人。
@MainActor @Observable
public final class AgentStatusModel {
    /// refreshInterval 是连着时的轮询间隔；retryInterval 是没连上时的。
    public static let refreshInterval: Duration = .seconds(15)
    public static let retryInterval: Duration = .seconds(5)

    /// status 是最后一次读到的状态；还没读到过是 nil。
    public private(set) var status: AgentStatus?

    private let api: any AgentStatusAPI
    private let clock: any Clock<Duration>
    let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?

    public init(api: any AgentStatusAPI, clock: any Clock<Duration> = ContinuousClock()) {
        self.api = api
        self.clock = clock
    }

    /// 页面被换掉时视图模型随之释放，轮询要跟着停。
    isolated deinit {
        polling?.stop()
    }

    /// isDown 是明确知道没连上：状态还没读到、或读到的是「连着」都不算。
    public var isDown: Bool { status?.connected == false }

    /// banner 是 Codex 服务有问题时页面顶上的横幅。
    var banner: AgentBanner? { AgentPresentation.banner(for: status) }

    /// interval 是此刻该用的轮询间隔。
    private var interval: Duration { isDown ? Self.retryInterval : Self.refreshInterval }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次。已经在轮询就什么也不做。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: interval, clock: clock) { [weak self] in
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

    /// refresh 立刻读一次并等它读完：「重新检查」与下拉刷新走它；已经有一次在跑就并入它。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    // MARK: 读取

    /// load 读一次。读不到就沿用上一次的；晚于更新的一次发出的读取，结果直接丢掉。
    func load() async {
        let ticket = gate.begin()
        let fresh: AgentStatus
        do {
            fresh = try await api.status()
        } catch {
            // 取不到就沿用上一次的：横幅只在明确知道「没连上」时出现。取消（离开页面）也走这里。
            return
        }
        if Task.isCancelled { return }
        guard gate.isCurrent(ticket) else { return }
        status = fresh
        polling?.interval = interval
    }
}
