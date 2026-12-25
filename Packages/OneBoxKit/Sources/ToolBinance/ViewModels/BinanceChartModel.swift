import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// BinanceChartModel 管下单弹层里的 K 线图：弹层打开时每 5 秒读一次，关上就停；每个周期读过的 K 线留在内存里，
/// 关上再打开、切到别的周期再切回来，都先拿它画，只补最新的几根（合并规则见 `BinanceKlineStore`）。
/// 弹层顶部的最新成交价由弹层经 `setLive` 交进来，叠在还没收盘的最后一根上，图与顶部才是同一个数（见 `BinanceLivePrice`）。
/// 行为对齐 Web 的 `KlineChart.vue` 与 `OrderDialog.vue`：读失败时图上的东西原样留着，在图下面说明原因并自动重试；
/// 同一时刻只认最后发出的那次读取。
@MainActor @Observable
public final class BinanceChartModel {
    /// pollInterval 是展开时读 K 线的间隔：OneBox 的 K 线缓存两秒一刷，轮询比它慢一点，
    /// 最新一根的收盘价跟得上，又不会让每个人的页面都在满速打它。
    public static let pollInterval: Duration = .seconds(5)
    /// crosshairLinger 是手指离开屏幕后十字线还留多久。
    public static let crosshairLinger: Duration = .seconds(1)

    /// isOpen 是图展开着没有。
    public private(set) var isOpen = false
    /// interval 是此刻看的周期。
    public private(set) var interval = BinanceKlineInterval.standard
    /// candles 是手上这个周期的 K 线，按开盘时间升序，最后一根已经叠上了顶部的最新价；
    /// `averages` 是三条均线，与 `BinanceEMALine.allCases` 一一对应、与 `candles` 等长。
    public private(set) var candles: [BinanceCandle] = []
    public private(set) var averages: [[Double?]] = BinanceEMALine.allCases.map { _ in [] }
    /// isLoaded 为真时这个周期读到过回答（哪怕是空的）：内存里有，或者刚读成功。
    public private(set) var isLoaded = false
    /// failure 是最近一次读取失败的原因；空串是没有失败。
    public private(set) var failure = ""
    /// offset 是图往回翻了多少根；0 是贴着最新。
    public private(set) var offset = 0
    /// selectedOpenTime 是十字线选中的那一根的开盘时间；十字线隐藏时是 nil，读屏读数回到最新一根。
    public private(set) var selectedOpenTime: Int64?
    /// crosshairPrice 是水平十字线的价格；十字线隐藏、翻动、换周期就收起。
    public private(set) var crosshairPrice: Double?
    /// isCrosshairHeld 是长按的手指还在图上：图自己接住触摸，外面的滚动先停住。
    public private(set) var isCrosshairHeld = false

    public private(set) var symbol = ""

    private let api: any BinanceKlineAPI
    private let clock: any Clock<Duration>
    private var store = BinanceKlineStore()
    private let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?
    /// fetched 是读到的 K 线，不含顶部价格的叠加；`live` 是页面交进来的顶部价格。两样一变都要重算 `candles` 与 `averages`。
    @ObservationIgnored private var fetched: [BinanceCandle] = []
    @ObservationIgnored private var live: BinanceLiveQuote?
    /// crosshairHideTask 是松手后的隐藏计时；`crosshairHideGeneration` 让被撤掉的那一轮醒来也认得出自己作废了。
    @ObservationIgnored private var crosshairHideTask: Task<Void, Never>?
    @ObservationIgnored private var crosshairHideGeneration = 0

    public init(api: any BinanceKlineAPI, clock: any Clock<Duration> = ContinuousClock()) {
        self.api = api
        self.clock = clock
    }

    /// 页面被换掉时视图模型随之释放，轮询与十字线的隐藏计时都要停。
    isolated deinit {
        polling?.stop()
        crosshairHideTask?.cancel()
    }

    // MARK: 派生

    /// frame 是此刻要画的那一屏。
    var frame: BinanceKlineFrame {
        BinanceKlineFrame(candles: candles, averages: averages, offset: offset, interval: interval)
    }

    /// readout 是给读屏软件读的读数（点中或最新那一根的时间与开高低收）；一根 K 线都没有时是 nil。
    var readout: BinanceKlineReadout? {
        BinanceKlineReadout(candles: candles, selectedOpenTime: selectedOpenTime, interval: interval)
    }

    /// note 是图的位置上写的一句话。有图时没有；读到过却是空的，说云服务没有这个周期的数据；还在读才说正在读取；
    /// 读失败了不写，原因写在图下面（`failureText`）。
    public var note: String? {
        if !candles.isEmpty { return nil }
        if isLoaded { return BinanceMessages.klineEmpty }
        return failure.isEmpty ? BinanceMessages.klineLoading : nil
    }

    /// failureText 是图下面的一句说明；没有失败时是 nil。
    public var failureText: String? {
        failure.isEmpty ? nil : BinanceMessages.klineFailure(failure)
    }

    /// canShowLatest 为真时图翻到了更早的地方，可以回到最新。
    public var canShowLatest: Bool { offset > 0 }

    // MARK: 展开与周期

    /// setOpen 展开或收起图。展开时先用内存里读过的画，并立刻读一次；收起就停止轮询，在路上的读取结果也不再采用。
    public func bind(symbol: String) {
        guard symbol != self.symbol else { return }
        self.symbol = symbol
        store.reset(symbol: symbol)
        fetched = []
        candles = []
        averages = BinanceEMALine.allCases.map { _ in [] }
        isLoaded = false
        offset = 0
        clearCrosshair()
        failure = ""
    }

    public func setOpen(_ open: Bool) {
        guard open != isOpen else { return }
        isOpen = open
        if open {
            showKept()
            startPolling()
        } else {
            _ = gate.begin()
            polling?.stop()
            polling = nil
            clearCrosshair()
        }
    }

    /// choose 换周期：先用内存里读过的画，并立刻读一次新周期（不等下一次轮询）。位置与选中都回到初始，那是上一个周期的。
    public func choose(_ next: BinanceKlineInterval) {
        guard next != interval else { return }
        interval = next
        showKept()
        if isOpen { startPolling() }
    }

    /// pause 与 resume 对应应用进入后台与回到前台：后台不轮询，回来立刻补读一次。
    public func pause() { polling?.pause() }
    public func resume() { polling?.resume() }

    /// setLive 记下弹层顶部的最新成交价，叠到最后一根上；没有行情时传 nil。图没打开着也记，打开时就用得上。
    public func setLive(_ quote: BinanceLiveQuote?) {
        guard quote != live else { return }
        live = quote
        rebuild()
    }

    // MARK: 位置与选中

    /// pan 把图翻到离最新 `target` 根的位置，收进能翻到的范围；十字线显示着（包括松手后的 1 秒）不翻，隐藏后才能左右滑。
    public func pan(to target: Int) {
        guard selectedOpenTime == nil else { return }
        let next = BinanceKlineWindow(total: candles.count, offset: target).offset
        guard next != offset else { return }
        offset = next
    }

    /// showLatest 先收起十字线，再回到贴着最新一根的位置。
    public func showLatest() {
        clearCrosshair()
        pan(to: 0)
    }

    /// beginCrosshairHold 记下长按的手指已经落在图上：先撤掉上一轮松手后的隐藏计时。
    public func beginCrosshairHold() {
        isCrosshairHeld = true
        cancelCrosshairHide()
    }

    /// placeCrosshair 把十字线跟到手指下的那一格与高度：换格换竖线，同时换水平线的价格。
    /// 空着的格子（贴着最新时右边留的）与非有限的价格不收。
    public func placeCrosshair(slot: Int, price: Double) {
        guard price.isFinite else { return }
        let range = BinanceKlineWindow(total: candles.count, offset: offset).range
        let index = range.lowerBound + slot
        guard slot >= 0, range.contains(index) else { return }
        selectedOpenTime = candles[index].openTime
        crosshairPrice = price
        cancelCrosshairHide()
    }

    /// endCrosshairHold 记下手指离开屏幕：十字线再留 `crosshairLinger`（1 秒）后隐藏。
    public func endCrosshairHold() {
        isCrosshairHeld = false
        scheduleCrosshairHide()
    }

    /// cancelCrosshairHold 对应长按被系统打断：不等 1 秒，立刻收起。
    public func cancelCrosshairHold() {
        isCrosshairHeld = false
        clearCrosshair()
    }

    private func scheduleCrosshairHide() {
        cancelCrosshairHide()
        guard selectedOpenTime != nil else { return }
        let mine = crosshairHideGeneration
        crosshairHideTask = Task { [weak self, clock] in
            do { try await clock.sleep(for: Self.crosshairLinger) } catch { return }
            guard let self, self.crosshairHideGeneration == mine else { return }
            self.crosshairHideTask = nil
            self.clearCrosshair()
        }
    }

    private func cancelCrosshairHide() {
        crosshairHideGeneration += 1
        crosshairHideTask?.cancel()
        crosshairHideTask = nil
    }

    private func clearCrosshair() {
        cancelCrosshairHide()
        isCrosshairHeld = false
        selectedOpenTime = nil
        crosshairPrice = nil
    }

    // MARK: 读取

    private func startPolling() {
        polling?.stop()
        let loop = PollingLoop(interval: Self.pollInterval, clock: clock) { [weak self] in
            await self?.load()
        }
        polling = loop
        loop.start()
    }

    /// showKept 拿内存里读过的这个周期来画；没读过就是空的，等第一次读取回来。
    private func showKept() {
        fetched = store.candles(for: interval)
        candles = BinanceLivePrice.overlay(fetched, interval: interval, quote: live)
        averages = Self.averages(of: candles)
        isLoaded = !fetched.isEmpty
        failure = ""
        offset = 0
        clearCrosshair()
    }

    /// rebuild 用读到的 K 线与顶部的价格重新算出要画的 K 线与均线；没有变化就不动，免得白白重画与重算均线。
    private func rebuild() {
        let next = BinanceLivePrice.overlay(fetched, interval: interval, quote: live)
        guard next != candles else { return }
        candles = next
        averages = Self.averages(of: next)
    }

    /// load 读一次。收起与换周期都会取消在路上的那次读取，它收场时可能是各种错误，所以这样的结果一律不采用：
    /// 晚于更新的一次发出的读取（收起时让它作废）、或已经换了周期的，结果直接丢掉（读到的 K 线仍在缓存里，下次展开时有用）；
    /// 取消本身不是失败。
    func load() async {
        let sym = symbol
        guard !sym.isEmpty else { return }
        let target = interval
        let ticket = gate.begin()
        let result: Result<[BinanceCandle], any Error>
        do {
            result = .success(try await store.load(symbol: sym, target, using: api))
        } catch is CancellationError {
            return
        } catch {
            result = .failure(error)
        }
        guard gate.isCurrent(ticket), target == interval, sym == symbol else { return }
        switch result {
        case .success(let next):
            adopt(next)
        case .failure(let error):
            failure = describeError(error, fallback: BinanceMessages.klineReadFailed)
        }
    }

    /// adopt 把读到的 K 线换进来。往回翻着看的时候，右边缘的那根要仍在右边缘：新来的 K 线不能把读到一半的图推走；
    /// 没有变化（轮询多数时候读到的和手上一样）就不动，免得白白重画与重算均线。
    private func adopt(_ next: [BinanceCandle]) {
        isLoaded = true
        failure = ""
        guard next != fetched else { return }
        offset = BinanceKlineWindow.anchoredOffset(offset, from: fetched, to: next)
        fetched = next
        rebuild()
    }

    private static func averages(of candles: [BinanceCandle]) -> [[Double?]] {
        let closes = candles.map(\.close)
        return BinanceEMALine.allCases.map { BinanceEMA.series(closes, period: $0.period) }
    }
}
