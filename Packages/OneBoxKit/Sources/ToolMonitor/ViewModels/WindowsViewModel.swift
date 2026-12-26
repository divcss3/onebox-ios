import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// WindowsViewModel 管 Windows 主机标签页的读取与轮询：每秒读一次状态与历史，
/// 行为逐条对齐 Web 的 `WindowsMonitor.vue` 与 Linux 的 `MonitorViewModel`。
@MainActor @Observable
public final class WindowsViewModel {
    /// refreshInterval 固定一秒，与 Windows 程序的上报周期一致。
    public static let refreshInterval: Duration = .seconds(1)

    /// status 是最近一次读到的 Windows 状态；读到之前是 nil。
    public private(set) var status: WindowsStatus?
    /// hasStatus 单独存一份：`status` 每秒都变，只关心「读到过没有」的页面骨架不该跟着每秒重画。
    public private(set) var hasStatus = false
    /// history 是当前范围的历史；读到之前、以及刚换范围时是 nil。
    public private(set) var history: LoadedHistory?
    /// hasHistory 单独存一份：只关心「有没有」的视图不该每秒重画。
    public private(set) var hasHistory = false
    /// failure 是页面上写的失败原因；空串表示上一轮读取都成功了。
    public private(set) var failure = ""
    public private(set) var range: HistoryRange = .live
    /// labels 是横轴每一格的时刻，四张趋势图共用。
    public private(set) var labels: [String] = []
    public private(set) var trends: [TrendData] = []

    let api: any WindowsAPI
    private let clock: any Clock<Duration>
    private let timeZone: TimeZone
    /// generation 每换一次范围加一，理由与 Linux 的 MonitorViewModel 相同。
    private var generation = 0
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
        api: any WindowsAPI, clock: any Clock<Duration> = ContinuousClock(), timeZone: TimeZone = .current
    ) {
        self.api = api
        self.clock = clock
        self.timeZone = timeZone
    }

    isolated deinit {
        polling?.stop()
    }

    /// snapshot 是最近一份读数；离线时仍是最后一次上报的那份。
    public var snapshot: Snapshot? { status?.snapshot }
    public var hasSnapshot: Bool { status?.snapshot != nil }
    /// online 要同时有在线标记和一份可展示的读数。
    public var online: Bool { status?.online == true && status?.snapshot != nil }
    /// everConnected 说明收到过至少一次上报；离线时据此区分「掉线」与「从未连接」。
    public var everConnected: Bool {
        guard let status else { return false }
        return status.lastSeen > 0 && status.snapshot != nil
    }

    public var hostname: String { WindowsPresentation.hostname(status) }

    // MARK: 轮询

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

    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    @discardableResult
    public func select(_ next: HistoryRange) -> Task<Void, Never> {
        guard next != range else { return Task {} }
        range = next
        generation += 1
        apply(history: nil)
        return Task { await self.refresh() }
    }

    // MARK: 读取

    func load() async {
        while true {
            let ticket = generation
            let wanted = range
            let base = history
            let since = base?.points.last?.t

            let errors = await withTaskGroup(of: (Int, (any Error)?).self) { group in
                group.addTask { await (0, self.fetchStatus()) }
                group.addTask { await (1, self.fetchHistory(range: wanted, since: since, base: base, ticket: ticket)) }
                var failures: [(order: Int, error: any Error)] = []
                for await (order, error) in group {
                    if let error { failures.append((order, error)) }
                }
                return failures.sorted { $0.order < $1.order }.map { $0.error }
            }
            if Task.isCancelled { return }
            if ticket != generation { continue }
            setFailure(errors.first.map { describeError($0) } ?? "")
            return
        }
    }

    private func setFailure(_ text: String) {
        if failure != text { failure = text }
    }

    private func fetchStatus() async -> (any Error)? {
        do {
            status = try await api.windowsSnapshot()
            if !hasStatus { hasStatus = true }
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
            let answer = try await api.windowsHistory(range: wanted, since: since)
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

extension WindowsViewModel: TrendSource {}
