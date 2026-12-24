import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// CaseViewModel 管「机箱温度」一节的读取与轮询：每 15 秒读一次温湿度曲线，行为逐条对齐 Web 的 `CaseSection.vue`。
@MainActor @Observable
public final class CaseViewModel {
    /// range 是选中的范围；换范围时旧范围的曲线立刻作废。
    public private(set) var range: CaseRange = .day
    /// hasHistory 单独存一份：读到之前、以及刚换范围时为假，图的位置写「正在加载…」。
    public private(set) var hasHistory = false
    /// failure 是页面上写的失败原因；空串表示上一轮读取成功了。
    public private(set) var failure = ""
    /// note 是传感器此刻状态的一句话；一切正常时没有话可说。
    public private(set) var note: StatusNote?
    /// latestReading 是传感器最后一次读到的温湿度与多久之前；从没读到过时为 nil。
    public private(set) var latestReading: CaseReading?
    /// reading 是「31.4 °C · 湿度 45.2% · 刚刚」；从没读到过读数时是空串。
    public private(set) var reading = ""
    /// labels 是横轴每一格的时刻，温度与湿度两张图共用。
    public private(set) var labels: [String] = []
    /// temperature 与 humidity 在读到之前是没有读数的占位曲线：图例照样写出「机箱 —」，与 Web 一致。
    public private(set) var temperature = CaseViewModel.series(.temperature, values: [])
    public private(set) var humidity = CaseViewModel.series(.humidity, values: [])
    public private(set) var temperatureAxis = ChartAxis.automatic(peak: 0)
    /// humidityAxis 固定到 100：相对湿度的满刻度就是 100。
    public let humidityAxis = ChartAxis.fixed(max: 100)

    let api: any CaseAPI
    private let clock: any Clock<Duration>
    private let timeZone: TimeZone
    /// generation 每换一次范围加一。请求在途时换了范围，它的答案就不能显示成现在这个范围的：
    /// 24 小时 5 分钟一格、3 天 15 分钟一格，是两张完全不同的图。
    private var generation = 0
    /// frame 是上一次画图用的输入：横轴只在步长或右端换格时才变，15 秒读一次绝大多数时候这一格没变，图也就不用重画。
    private struct Frame: Equatable {
        let range: CaseRange
        let step: Int
        let end: Int
        let points: [CasePoint]
    }
    @ObservationIgnored private var frame: Frame?
    /// chartBuilds 数画图用的数据重算了几次：测试靠它确认「什么都没变时不重算」。
    @ObservationIgnored private(set) var chartBuilds = 0
    @ObservationIgnored private var polling: PollingLoop?

    public init(api: any CaseAPI, clock: any Clock<Duration> = ContinuousClock(), timeZone: TimeZone = .current) {
        self.api = api
        self.clock = clock
        self.timeZone = timeZone
    }

    /// 一节被折叠或页面被换掉时视图模型随之释放，轮询要跟着停。
    isolated deinit {
        polling?.stop()
    }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次，之后每 15 秒一次。已经在轮询就什么也不做。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: CasePresentation.refreshInterval, clock: clock) { [weak self] in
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

    /// refresh 立刻读一次并等它读完：「重试」走它。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    /// select 换时间范围：旧范围的曲线立刻作废，马上按新范围重读。
    /// 状态在同一个同步段里改完：不然在途的请求可能赶在这之前回来，把旧范围的答案当成新范围的。
    /// 返回重读的那个任务，测试要等它时用。
    @discardableResult
    public func select(_ next: CaseRange) -> Task<Void, Never> {
        guard next != range else { return Task {} }
        range = next
        generation += 1
        apply(nil, range: next)
        return Task { await self.refresh() }
    }

    // MARK: 读取

    /// load 读一轮：答案属于已经换掉的范围就按现在的范围重来。
    func load() async {
        while true {
            let ticket = generation
            let wanted = range
            let answer: CaseHistory
            do {
                answer = try await api.caseHistory(range: wanted)
            } catch is CancellationError {
                // 离开页面时请求会以各种错误收场，那不是失败。
                return
            } catch {
                if Task.isCancelled { return }
                if ticket != generation { continue }
                setFailure(describeError(error))
                return
            }
            if Task.isCancelled { return }
            if ticket != generation { continue }
            apply(answer, range: wanted)
            setFailure("")
            return
        }
    }

    /// setFailure 只在原因变了才写：每轮都成功的页面不该每轮让读失败提示的视图重算一次。
    private func setFailure(_ text: String) {
        if failure != text { failure = text }
    }

    /// apply 记下答案，并在横轴或点变了的时候重算两张图。说明与读数的文字每轮都按答案重写，只在变了才赋值。
    private func apply(_ history: CaseHistory?, range wanted: CaseRange) {
        guard let history else {
            hasHistory = false
            frame = nil
            note = nil
            latestReading = nil
            reading = ""
            labels = []
            temperature = Self.series(.temperature, values: [])
            humidity = Self.series(.humidity, values: [])
            return
        }
        hasHistory = true
        let nextNote = CasePresentation.describe(history)
        if note != nextNote { note = nextNote }
        if latestReading != history.reading { latestReading = history.reading }
        let nextReading = history.reading.map(CasePresentation.describeReading) ?? ""
        if reading != nextReading { reading = nextReading }

        let end = history.step > 0 ? history.now - history.now % history.step : 0
        let candidate = Frame(range: wanted, step: history.step, end: end, points: history.points)
        guard candidate != frame else { return }
        frame = candidate
        chartBuilds += 1
        let grid = Series.timeGrid(now: end, step: history.step, seconds: CasePresentation.seconds(wanted))
        let momentRange = CasePresentation.momentRange(wanted)
        labels = grid.map { MonitorFormat.moment($0, range: momentRange, timeZone: timeZone) }
        temperature = Self.series(
            .temperature, values: CasePresentation.align(grid: grid, points: history.points, key: .temperature))
        temperatureAxis = ChartAxis.automatic(peak: ChartSeries.peak(of: temperature, stacked: false))
        humidity = Self.series(
            .humidity, values: CasePresentation.align(grid: grid, points: history.points, key: .humidity))
    }

    /// series 造图上唯一的一条曲线：温度用主色并填色，湿度用绿色、走右轴且不填色（左轴温度、右轴湿度）。
    private static func series(_ key: CaseKey, values: [Double?]) -> [ChartSeries] {
        let isTemperature = key == .temperature
        return [
            ChartSeries(
                id: isTemperature ? "temperature.value" : "humidity.value",
                label: isTemperature ? CaseMessages.temperatureName : CaseMessages.humidityName,
                color: isTemperature ? .accent : .success, values: values, fill: isTemperature,
                axis: isTemperature ? .left : .right)
        ]
    }
}
