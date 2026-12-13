import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// BinanceBusy 是正在进行的一次下单类操作：开仓、加仓、撤单、改止盈价或一键平仓。这些按钮共用，页面同一时刻只做一件。
public enum BinanceBusy: Sendable, Equatable {
    case open
    case add
    case cancel
    case tp
    case close
}

/// BinanceViewModel 管币安页的状态：读 `GET /api/binance/state`、按有没有持仓调整轮询节奏、连接出问题时的降级，
/// 以及开仓、加仓、撤单、改止盈价与一键平仓（会动真钱）。
/// 行为对齐 Web 的 `BinanceView.vue`：并发读取时只认最后发出的那一个；读到的状态是最后一次的样子，
/// 连接断了就继续显示它（并停用所有操作），而不是把整页撤掉；云服务连不上与 OneBox 自己的接口读失败是两回事，各有各的横幅。
@MainActor @Observable
public final class BinanceViewModel {
    /// busyInterval 是有持仓或挂单时的轮询间隔：价格和盈亏在动、成交随时可能发生，读得勤一点。
    public static let busyInterval: Duration = .seconds(1)
    /// idleInterval 是空闲时的间隔：云服务自己也只隔几秒刷新一次。
    public static let idleInterval: Duration = .seconds(2)

    /// state 是最后一次读到的、认得的状态。
    public private(set) var state: BinanceState?
    /// stats 是本地账本算的收益统计，和云服务连不连得上无关：读不到就保留上一份。
    public private(set) var stats: BinanceStats?
    /// link 是 OneBox 与云服务之间那条线的状态。
    public private(set) var link: BinanceLink?
    /// failure 是读 OneBox 自己的接口失败了（网络断了、服务器 500）；云服务连不上不算，那是 `link` 里的状态。空串是没有失败。
    public private(set) var failure = ""
    /// busy 是正在进行的下单类操作；没有在做时是 nil。按钮据此转圈、停用。
    public private(set) var busy: BinanceBusy?
    /// uncertain 是上一次不知道有没有执行的操作留下的话：它要一直摆在屏幕上，直到用户看过（`dismissUncertainty`）
    /// 或之后有一次操作成功了；吐司几秒就没了，而这种时候最该先去看一眼持仓。空串是没有。
    public private(set) var uncertain = ""

    let api: any BinanceAPI
    private let toasts: ToastCenter
    private let clock: any Clock<Duration>
    let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?

    /// init 的 `toasts` 是外壳那一份：操作成功与失败的提示都经它弹出。
    public init(
        api: any BinanceAPI, toasts: ToastCenter = ToastCenter(), clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.api = api
        self.toasts = toasts
        self.clock = clock
    }

    /// 页面被换掉时视图模型随之释放，轮询要跟着停。
    isolated deinit {
        polling?.stop()
    }

    // MARK: 派生

    /// isDegraded 为真时手里的数据不是最新的：读自己的接口失败，或者线上有话要说。
    public var isDegraded: Bool {
        !failure.isEmpty || (link.map { $0.status != BinanceLink.ok } ?? false)
    }

    /// shown 是页面该摆的状态：数据不是最新的时候不能凭它下单，操作一律停用，表单本身留着。
    public var shown: BinanceState? {
        guard let state, isDegraded else { return state }
        return state.blocking(reason: BinanceMessages.blockedReason)
    }

    /// order 是两张方向卡的顺序：多头在前；只有空头持有仓位而多头没有时，空头排到前面，手上有仓位的那一边先出现。
    /// 只挂着单、还没成交的不算。
    public var order: [BinanceSide] {
        guard let state, state.short.position != nil, state.long.position == nil else { return [.long, .short] }
        return [.short, .long]
    }

    /// isLoading 为真时还什么都没读到：状态、线与失败都还没有。
    public var isLoading: Bool { state == nil && link == nil && failure.isEmpty }

    /// interval 是此刻该用的轮询间隔：有持仓或挂单时勤一点。
    var interval: Duration {
        guard let state, BinanceSide.allCases.contains(where: { state[$0].position != nil || state[$0].entry != nil })
        else { return Self.idleInterval }
        return Self.busyInterval
    }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次，之后按持仓情况每 1 或 2 秒一次。已经在轮询就什么也不做。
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

    /// refresh 立刻读一次并等它读完：「重试」与下拉刷新走它；已经有一次在跑就并入它。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    // MARK: 读取

    /// load 读一次。取消不是失败（离开页面时请求会以各种错误收场）；晚于更新的一次发出的读取，结果直接丢掉。
    func load() async {
        let ticket = gate.begin()
        let result: Result<BinanceReply, any Error>
        do {
            result = .success(try await api.state())
        } catch is CancellationError {
            return
        } catch {
            result = .failure(error)
        }
        // 离开页面时请求会以各种错误收场，所以取消要在这里统一判断，不能只认 `CancellationError`。
        if Task.isCancelled { return }
        guard gate.isCurrent(ticket) else { return }
        switch result {
        case .success(let reply): apply(reply)
        case .failure(let error): failure = describeError(error)
        }
    }

    /// apply 把一次回应记进来。
    func apply(_ reply: BinanceReply) {
        failure = ""
        if let stats = reply.stats { self.stats = stats }
        switch reply.state {
        case .outdated:
            // 旧版云服务回的状态里没有两个方向：页面不认得，也不能照它下单；旧的状态留着，不覆盖。
            link = BinanceLink(status: BinanceLink.failed, message: BinanceMessages.outdated)
        case .current(let current):
            link = reply.link
            state = current
        case .absent:
            link = reply.link
            // 地址或密钥刚被改过或清掉：旧地址上读到的东西不能再摆在那里。
            if reply.link.status == BinanceLink.notConfigured || reply.link.status == BinanceLink.invalidConfig {
                state = nil
            }
        }
        polling?.interval = interval
    }

    // MARK: 下单类操作

    /// open、add、cancel、setTp 与 close 各做一件事。同一刻只做一件：已经有一件在做就什么也不做，
    /// 所以同一个瞬间点两次也只会发一单。
    public func open(_ request: BinanceOpenRequest) async {
        let name = BinanceFormat.sideName(request.side)
        await perform(.open, done: BinanceMessages.opened(name)) { try await $0.open(request) }
    }

    public func add(_ request: BinanceAddRequest) async {
        let name = BinanceFormat.sideName(request.side)
        await perform(.add, done: BinanceMessages.added(name)) { try await $0.add(request) }
    }

    public func cancel(_ request: BinanceCancelRequest) async {
        let name = BinanceFormat.sideName(request.side)
        await perform(.cancel, done: BinanceMessages.cancelled(name)) { try await $0.cancel(request) }
    }

    public func setTp(_ request: BinanceTpRequest) async {
        let name = BinanceFormat.sideName(request.side)
        let done = BinanceMessages.tpChanged(name: name, price: request.tpPrice)
        await perform(.tp, done: done) { try await $0.setTp(request) }
    }

    public func close(_ request: BinanceCloseRequest) async {
        let name = BinanceFormat.sideName(request.side)
        await perform(.close, done: BinanceMessages.closed(name)) { try await $0.close(request) }
    }

    /// dismissUncertainty 是用户看过「结果不确定」的说明。
    public func dismissUncertainty() {
        uncertain = ""
    }

    /// perform 做一件事：成功就用回应里的新状态；失败就立刻重读，看清实际情况之前一直保持忙碌。
    private func perform(
        _ kind: BinanceBusy, done: String, task: (any BinanceTradeAPI) async throws -> BinanceReply
    ) async {
        guard busy == nil else { return }
        busy = kind
        defer { busy = nil }
        do {
            let reply = try await task(api)
            // 回应比在它之前发出的任何读取都新：让还在路上的读取作废，免得它们后到、把页面退回到下单之前的样子。
            _ = gate.begin()
            apply(reply)
            uncertain = ""
            toasts.success(done)
        } catch {
            // 失败的原话照实弹出；「不确定」还要留在屏幕上，吐司几秒就没了。
            if !(error is CancellationError), !isGateRefusal(error) { toasts.error(describeError(error)) }
            let doubt = BinanceDoubt.message(for: error)
            if !doubt.isEmpty { uncertain = doubt }
            await load()
        }
    }
}
