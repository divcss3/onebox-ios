import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// LoadedHistory 是已经收到的某个范围的历史：`points` 是一路并进来的增量，不是每次整份重取。
public struct LoadedHistory: Equatable, Sendable {
    public let range: HistoryRange
    public let step: Int
    public let now: Int
    public let points: [HistoryPoint]
}

/// TrendData 是趋势区一张图要画的东西。它随历史一起重算，而不是每次刷新界面都重算。
public struct TrendData: Identifiable, Sendable {
    public let spec: TrendSpec
    public let series: [ChartSeries]
    public let axis: ChartAxis
    public var id: String { spec.id }
}

/// MonitorViewModel 管服务器监控页的读取与轮询：每秒读一次快照与历史，行为逐条对齐 Web 的 `MonitorView.vue`。
@MainActor @Observable
public final class MonitorViewModel {
    /// refreshInterval 固定一秒，与服务器的采样周期一致，页面上没有调它的地方。
    public static let refreshInterval: Duration = .seconds(1)

    /// snapshot 是最近一次读到的此刻读数；读到之前是 nil。
    public private(set) var snapshot: Snapshot?
    /// hasSnapshot 单独存一份：`snapshot` 每秒都变，只关心「读到过没有」的页面骨架不该跟着每秒重画。
    public private(set) var hasSnapshot = false
    /// history 是当前范围的历史；读到之前、以及刚换范围时是 nil。
    public private(set) var history: LoadedHistory?
    /// hasHistory 单独存一份：`history` 每秒都变（`now` 在走），只关心「有没有」的视图不该跟着重画。
    public private(set) var hasHistory = false
    /// failure 是页面上写的失败原因；空串表示上一轮读取都成功了。
    public private(set) var failure = ""
    public private(set) var range: HistoryRange = .live
    /// labels 是横轴每一格的时刻，四张趋势图共用。
    public private(set) var labels: [String] = []
    public private(set) var trends: [TrendData] = []

    let api: any MonitorAPI
    private let clock: any Clock<Duration>
    private let timeZone: TimeZone
    /// generation 每换一次范围加一。请求在途时换了范围（甚至换过去又换回来），它的答案就不能并进现在的历史：
    /// 增量只是「某个旧历史之后的新点」，加到别的历史上会得到一条缺了大半的曲线。
    private var generation = 0
    /// frame 是上一次画图用的输入：横轴只在步长或右端换格时才变，慢的范围（24 小时、7 天）每秒读一次，
    /// 绝大多数时候什么都没变，图也就不用重画。
    private struct Frame: Equatable {
        let range: HistoryRange
        let step: Int
        let end: Int
        let points: [HistoryPoint]
    }
    @ObservationIgnored private var frame: Frame?
    /// chartBuilds 数画图用的数据重算了几次：测试靠它确认「什么都没变时不重算」。
    @ObservationIgnored private(set) var chartBuilds = 0
    @ObservationIgnored private var polling: PollingLoop?

    public init(
        api: any MonitorAPI, clock: any Clock<Duration> = ContinuousClock(), timeZone: TimeZone = .current
    ) {
        self.api = api
        self.clock = clock
        self.timeZone = timeZone
    }

    /// 页面被整个换掉（切换应用、退出登录）时视图模型随之释放，轮询要跟着停：
    /// 根页面被别的页面盖住时也会消失，那时轮询还得继续，所以停止不放在 `onDisappear` 里。
    isolated deinit {
        polling?.stop()
    }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次，之后每秒一次。页面出现时调；已经在轮询就什么也不做。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: Self.refreshInterval, clock: clock) { [weak self] in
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

    /// activate 在页面看得见且切到这个主机时调用：第一次就启动轮询，之后从暂停补一次。
    public func activate() {
        if polling == nil {
            start()
        } else {
            resume()
        }
    }

    public func deactivate() { pause() }

    /// refresh 立刻读一次并等它读完：下拉刷新与「重试」都走它。
    /// 在轮询里读（并入已经在跑的那一次），好让下拉刷新被取消时不连带取消读取。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    /// select 换时间范围：旧范围的历史立刻作废，马上按新范围重读。
    /// 状态在同一个同步段里改完：不然在途的请求可能赶在这之前回来，把旧范围的答案当成新范围的。
    /// 返回重读的那个任务，测试要等它时用。
    @discardableResult
    public func select(_ next: HistoryRange) -> Task<Void, Never> {
        guard next != range else { return Task {} }
        range = next
        generation += 1
        apply(history: nil)
        return Task { await self.refresh() }
    }

    // MARK: 读取

    /// load 读一轮：快照与历史两个请求各自成败、各自到了就各自显示。
    /// 历史慢，不该拖着已经到了的读数不出现；一个失败也不该丢掉另一个。
    func load() async {
        while true {
            let ticket = generation
            let wanted = range
            let base = history
            // 已有这个范围的历史就只要比它新的点，没有就整段取。
            let since = base?.points.last?.t

            let errors = await withTaskGroup(of: (Int, (any Error)?).self) { group in
                group.addTask { await (0, self.fetchSnapshot()) }
                group.addTask { await (1, self.fetchHistory(range: wanted, since: since, base: base, ticket: ticket)) }
                var failures: [(order: Int, error: any Error)] = []
                for await (order, error) in group {
                    if let error { failures.append((order, error)) }
                }
                // 失败原因取第一个：按「快照、历史」的顺序，而不是谁先到。
                return failures.sorted { $0.order < $1.order }.map { $0.error }
            }
            // 离开页面时请求会以各种错误收场，那不是失败。
            if Task.isCancelled { return }
            // 历史的答案已经被丢掉了：按现在的范围重来。
            if ticket != generation { continue }
            setFailure(errors.first.map { describeError($0) } ?? "")
            return
        }
    }

    /// setFailure 只在原因变了才写：每秒都成功的页面不该每秒让读失败提示的视图重算一次。
    private func setFailure(_ text: String) {
        if failure != text { failure = text }
    }

    private func fetchSnapshot() async -> (any Error)? {
        do {
            snapshot = try await api.snapshot()
            if !hasSnapshot { hasSnapshot = true }
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            return error
        }
    }

    private func fetchHistory(range wanted: HistoryRange, since: Int?, base: LoadedHistory?, ticket: Int) async
        -> (any Error)?
    {
        do {
            let answer = try await api.history(range: wanted, since: since)
            guard ticket == generation else { return nil }
            apply(
                history: LoadedHistory(
                    range: wanted, step: answer.step, now: answer.now,
                    points: Series.merge(
                        existing: base?.points ?? [], incoming: answer.points, cutoff: answer.now - wanted.seconds)))
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            return error
        }
    }

    /// apply 记下历史，并在横轴或点变了的时候重算每张图。
    private func apply(history next: LoadedHistory?) {
        history = next
        hasHistory = next != nil
        guard let next else {
            frame = nil
            labels = []
            trends = []
            return
        }
        let end = next.step > 0 ? next.now - next.now % next.step : 0
        let candidate = Frame(range: next.range, step: next.step, end: end, points: next.points)
        guard candidate != frame else { return }
        frame = candidate
        chartBuilds += 1
        let grid = Series.timeGrid(now: end, step: next.step, seconds: next.range.seconds)
        labels = grid.map { MonitorFormat.moment($0, range: next.range, timeZone: timeZone) }
        let rows = Series.align(grid: grid, points: next.points)
        trends = Trends.all.map { spec in
            let series = spec.series(rows: rows)
            return TrendData(spec: spec, series: series, axis: spec.axis(for: series))
        }
    }
}
