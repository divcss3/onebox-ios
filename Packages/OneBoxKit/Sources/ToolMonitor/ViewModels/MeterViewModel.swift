import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// UsageLimits 是用电量能看的月份范围（保留窗口的起点与当月）。
public struct UsageLimits: Equatable, Sendable {
    public let from: String
    public let to: String
}

/// MeterViewModel 管「电量」一节的读取与轮询，行为逐条对齐 Web 的 `ElectricitySection.vue`：
/// 插座状态与功率曲线每 5 秒读一次（曲线带 `since` 只补新增的点），用电量每 30 秒读一次，两条线各自成败、互不拖累。
@MainActor @Observable
public final class MeterViewModel {
    // MARK: 状态与功率

    /// status 是最近一次读到的插座状态；读到之前是 nil。
    public private(set) var status: MeterStatus?
    /// failure 是页面上写的失败原因（状态与功率曲线共用）；空串表示上一轮读取都成功了。
    public private(set) var failure = ""
    /// hasPower 单独存一份：读到之前为假，图的位置写「正在加载…」。
    public private(set) var hasPower = false
    /// labels 是功率曲线横轴每一格的时刻。
    public private(set) var labels: [String] = []
    public private(set) var powerSeries: [ChartSeries] = []
    public private(set) var powerAxis = ChartAxis.automatic(peak: 0)

    // MARK: 用电量

    /// by 是统计的口径：按日看某个月，或按月看整个保留窗口。
    public private(set) var by: UsageBy = .day
    /// month 是看的哪个月；nil 是交给服务器，也就是当月，这样跨月之后「当月」会自己跟着走。
    public private(set) var month: String?
    /// usage 是当前选择的答案；读到之前、以及刚换选择时是 nil。
    public private(set) var usage: Usage?
    /// limits 是能看的月份范围。换月的那一刻 `usage` 被清空，翻月按钮却不该跟着闪成禁用，所以单独留一份。
    public private(set) var limits: UsageLimits?
    public private(set) var usageFailure = ""
    /// bars 是用电量柱图要画的东西；`usage` 没回来时是 nil。
    public private(set) var bars: Bars?

    let api: any MeterAPI
    /// device 决定读 Linux 还是 Windows 的插座；统计彼此独立。
    public let device: MeterDevice
    private let clock: any Clock<Duration>
    private let timeZone: TimeZone
    /// generation 每换一次口径或月份加一。请求在途时换了选择，它的答案就不能显示成现在这个选择的：
    /// 一个月的每天和十二个月的每月画在同一张图上，是两张完全不同的图。
    private var generation = 0

    /// LoadedPower 是已经收到的功率曲线：`points` 是一路并进来的增量，不是每次整份重取。
    private struct LoadedPower {
        let now: Int
        let points: [PowerPoint]
    }
    @ObservationIgnored private var power: LoadedPower?
    /// frame 是上一次画功率曲线用的输入：横轴只在右端换分钟时才变，5 秒读一次绝大多数时候这一格没变，图也就不用重画。
    private struct Frame: Equatable {
        let end: Int
        let points: [PowerPoint]
    }
    @ObservationIgnored private var frame: Frame?
    /// chartBuilds 数画功率曲线用的数据重算了几次：测试靠它确认「什么都没变时不重算」。
    @ObservationIgnored private(set) var chartBuilds = 0
    /// loadedPoints 是已经收到的功率点（滑出十二小时的已被放掉）：测试靠它确认窗口外的点不会越积越多。
    var loadedPoints: [PowerPoint] { power?.points ?? [] }

    /// powerPeak 是十二小时里报过的最高功率；还没有点时为 nil（页面写破折号）。
    public var powerPeak: Double? {
        guard let points = power?.points, !points.isEmpty else { return nil }
        return points.map(\.w).reduce(0, max)
    }

    /// powerIsEmpty 是已经有曲线却一个点都没有：图的位置写「暂无数据」，不画一张空图。
    public var powerIsEmpty: Bool {
        hasPower && (powerSeries.first?.values.allSatisfy { $0 == nil } ?? true)
    }
    @ObservationIgnored private var statusPolling: PollingLoop?
    @ObservationIgnored private var usagePolling: PollingLoop?

    public init(
        api: any MeterAPI, device: MeterDevice = .linux, clock: any Clock<Duration> = ContinuousClock(),
        timeZone: TimeZone = .current
    ) {
        self.api = api
        self.device = device
        self.clock = clock
        self.timeZone = timeZone
    }

    /// 一节被折叠或页面被换掉时视图模型随之释放，两条轮询要跟着停。
    isolated deinit {
        statusPolling?.stop()
        usagePolling?.stop()
    }

    // MARK: 轮询

    /// start 开始轮询：两条线各自立刻读一次，之后按各自的间隔。已经在轮询就什么也不做。
    public func start() {
        guard statusPolling == nil else { return }
        let status = PollingLoop(interval: Electricity.statusInterval, clock: clock) { [weak self] in
            await self?.loadStatus()
        }
        let usage = PollingLoop(interval: Electricity.usageInterval, clock: clock) { [weak self] in
            await self?.loadUsage()
        }
        statusPolling = status
        usagePolling = usage
        status.start()
        usage.start()
    }

    public func stop() {
        statusPolling?.stop()
        usagePolling?.stop()
        statusPolling = nil
        usagePolling = nil
    }

    /// pause 与 resume 对应应用进入后台与回到前台：后台不轮询，回来立刻补读一次。
    public func pause() {
        statusPolling?.pause()
        usagePolling?.pause()
    }

    public func resume() {
        statusPolling?.resume()
        usagePolling?.resume()
    }

    /// refreshStatus 立刻读一次状态与功率曲线并等它读完：「重试」走它。
    public func refreshStatus() async {
        if let statusPolling {
            await statusPolling.refresh()
        } else {
            await loadStatus()
        }
    }

    /// refreshUsage 立刻读一次用电量并等它读完。
    public func refreshUsage() async {
        if let usagePolling {
            await usagePolling.refresh()
        } else {
            await loadUsage()
        }
    }

    // MARK: 状态与功率

    /// loadStatus 读一轮：状态与功率曲线两个请求各自成败、各自到了就各自显示，一个失败不该丢掉另一个。
    /// 已有曲线就只要从最后一分钟起的点；那一分钟读第一遍时可能还没走完，服务器会连它一起给，合并时以新的为准。
    func loadStatus() async {
        let base = power?.points ?? []
        let since = base.last?.t
        let errors = await withTaskGroup(of: (Int, (any Error)?).self) { group in
            group.addTask { await (0, self.fetchStatus()) }
            group.addTask { await (1, self.fetchPower(since: since, base: base)) }
            var failures: [(order: Int, error: any Error)] = []
            for await (order, error) in group {
                if let error { failures.append((order, error)) }
            }
            // 失败原因取第一个：按「状态、曲线」的顺序，而不是谁先到。
            return failures.sorted { $0.order < $1.order }.map { $0.error }
        }
        // 离开页面时请求会以各种错误收场，那不是失败。
        if Task.isCancelled { return }
        setFailure(errors.first.map { describeError($0) } ?? "")
    }

    private func setFailure(_ text: String) {
        if failure != text { failure = text }
    }

    private func fetchStatus() async -> (any Error)? {
        do {
            let answer = try await api.status(device: device)
            // 轮询被停下后，在途的请求即使照常回来（传输层不一定因取消而抛错），答案也不再落到页面上。
            if Task.isCancelled { return nil }
            if status != answer { status = answer }
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            return error
        }
    }

    private func fetchPower(since: Int?, base: [PowerPoint]) async -> (any Error)? {
        do {
            let answer = try await api.power(since: since, device: device)
            if Task.isCancelled { return nil }
            let end = answer.now - answer.now % Electricity.powerStep
            let merged = Electricity.mergePower(
                existing: base, incoming: answer.points, cutoff: end - Electricity.powerSeconds)
            power = LoadedPower(now: answer.now, points: merged)
            applyPower(end: end, points: merged)
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            return error
        }
    }

    /// applyPower 在横轴或点变了的时候重算功率曲线。
    private func applyPower(end: Int, points: [PowerPoint]) {
        if !hasPower { hasPower = true }
        let candidate = Frame(end: end, points: points)
        guard candidate != frame else { return }
        frame = candidate
        chartBuilds += 1
        let grid = Series.timeGrid(now: end, step: Electricity.powerStep, seconds: Electricity.powerSeconds)
        labels = grid.map { MonitorFormat.moment($0, range: .day, timeZone: timeZone) }
        powerSeries = [
            ChartSeries(
                id: "power.value", label: MeterMessages.powerSeries, color: .accent,
                values: Electricity.alignPower(grid: grid, points: points), fill: true)
        ]
        powerAxis = ChartAxis.automatic(peak: ChartSeries.peak(of: powerSeries, stacked: false))
    }

    // MARK: 用电量

    /// shownMonth 是按日看的哪个月：选了就是选的，没选是服务器回的当月，都没有就是能看的最晚一个月。
    public var shownMonth: String {
        if let month { return month }
        if let usage, !usage.month.isEmpty { return usage.month }
        return limits?.to ?? ""
    }

    public var canGoToPreviousMonth: Bool {
        guard let limits, !shownMonth.isEmpty else { return false }
        return shownMonth > limits.from
    }

    public var canGoToNextMonth: Bool {
        guard let limits, !shownMonth.isEmpty else { return false }
        return shownMonth < limits.to
    }

    /// selectBy 换统计口径：旧选择的答案立刻作废，马上重读。
    /// 状态在同一个同步段里改完：不然在途的请求可能赶在这之前回来，把旧选择的答案当成新选择的。
    /// 返回重读的那个任务，测试要等它时用。
    @discardableResult
    public func selectBy(_ next: UsageBy) -> Task<Void, Never> {
        guard next != by else { return Task {} }
        by = next
        return invalidateUsage()
    }

    /// stepMonth 翻到前一个月（`-1`）或后一个月（`1`）；走到头就不动。
    /// 走回当月就把选择还给服务器，不停在一个已经过去的月份上。
    @discardableResult
    public func stepMonth(_ delta: Int) -> Task<Void, Never> {
        guard delta < 0 ? canGoToPreviousMonth : canGoToNextMonth else { return Task {} }
        let next = Electricity.shiftMonth(shownMonth, by: delta)
        let wanted: String? = next == limits?.to ? nil : next
        guard wanted != month else { return Task {} }
        month = wanted
        return invalidateUsage()
    }

    private func invalidateUsage() -> Task<Void, Never> {
        generation += 1
        usage = nil
        bars = nil
        return Task { await self.refreshUsage() }
    }

    /// loadUsage 读一轮：答案属于已经换掉的选择就按现在的选择重来。
    func loadUsage() async {
        while true {
            let ticket = generation
            let wantedBy = by
            let wantedMonth = wantedBy == .day ? month : nil
            let answer: Usage
            do {
                answer = try await api.usage(by: wantedBy, month: wantedMonth, device: device)
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled { return }
                if ticket != generation { continue }
                if usageFailure != describeError(error) { usageFailure = describeError(error) }
                return
            }
            if Task.isCancelled { return }
            if ticket != generation { continue }
            if usage != answer { usage = answer }
            let nextLimits = UsageLimits(from: answer.from, to: answer.to)
            if limits != nextLimits { limits = nextLimits }
            let nextBars =
                answer.by == UsageBy.day.rawValue ? Electricity.dayBars(answer) : Electricity.monthBars(answer)
            if bars != nextBars { bars = nextBars }
            if !usageFailure.isEmpty { usageFailure = "" }
            return
        }
    }
}
