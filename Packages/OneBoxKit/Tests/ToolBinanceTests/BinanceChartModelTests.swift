import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

/// K 线图的读取对齐 Web 的 `KlineChart.vue` 与 `OrderDialog.vue`：弹层打开才每 5 秒读一次，关上就停；读过的 K 线留在内存里，
/// 只补最新的几根；读失败时图上的东西原样留着，在图下面说明原因并自动重试；同一时刻只认最后发出的那次读取。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BinanceChartModelTests {
    private struct ThrowingKlineAPI: BinanceKlineAPI {
        let error: any Error

        func klines(symbol: String, interval: BinanceKlineInterval, from: Int64?) async throws -> BinanceKlines {
            throw error
        }
    }

    private func make(_ api: ScriptedKlineAPI, clock: ManualClock = ManualClock()) -> BinanceChartModel {
        let model = BinanceChartModel(api: api, clock: clock)
        model.bind(symbol: "BTCUSDT")
        return model
    }

    /// opened 是展开并读完第一次之后的图，手上是序号 `0...last` 的 K 线。
    private func opened(last: Int = 139, clock: ManualClock = ManualClock()) async -> (
        BinanceChartModel, ScriptedKlineAPI
    ) {
        let api = ScriptedKlineAPI()
        api.answer(candles(0, last))
        let model = make(api, clock: clock)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        return (model, api)
    }

    private let cloudDown = ApiError(status: 502, message: "云服务暂时没有回应")

    // MARK: 一开始

    @Test("一开始是收起的，看十五分钟线，什么也没读")
    func startsClosed() {
        let api = ScriptedKlineAPI()
        let model = make(api)
        #expect(!model.isOpen)
        #expect(model.interval == .minutes15)
        #expect(model.candles.isEmpty)
        #expect(model.averages.count == 3)
        #expect(model.readout == nil)
        #expect(model.frame.slots == 0)
        #expect(model.frame.bars.isEmpty)
        #expect(model.offset == 0)
        #expect(model.selectedOpenTime == nil)
        #expect(!model.canShowLatest)
        #expect(api.calls.isEmpty)
    }

    @Test("展开就读一次：K 线与三条均线都在，没有失败也没有说明")
    func openingReadsOnce() async {
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        let model = make(api)
        model.setOpen(true)
        #expect(model.isOpen)
        #expect(await eventually { model.isLoaded })
        #expect(api.calls == [.init(interval: .minutes15, from: nil)])
        #expect(model.candles == candles(0, 99))
        #expect(model.averages.count == 3)
        #expect(model.averages.allSatisfy { $0.count == 100 })
        // 均线是收盘价算出来的：样例里开盘比收盘低 0.25，用错了价格就对不上。
        let closes = candles(0, 99).map(\.close)
        for (index, line) in BinanceEMALine.allCases.enumerated() {
            #expect(model.averages[index] == BinanceEMA.series(closes, period: line.period), "\(line.name)")
        }
        #expect(model.failure.isEmpty)
        #expect(model.failureText == nil)
        #expect(model.note == nil)
        #expect(model.frame.bars.count == 60)
        #expect(model.readout?.bar == BinanceKlineFormat.bar(candle(99), interval: .minutes15))
        model.setOpen(false)
    }

    @Test("图的位置上的那句话：读之前是「正在读取」，读到了却是空的就说云服务没有这个周期")
    func noteFollowsTheState() async {
        let api = ScriptedKlineAPI()
        api.answer([])
        let model = make(api)
        #expect(model.note == BinanceMessages.klineLoading)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        #expect(model.note == BinanceMessages.klineEmpty)
        #expect(model.candles.isEmpty)
        #expect(model.failureText == nil)
        model.setOpen(false)
    }

    @Test("只读到一根 K 线也画图：位置上不再写说明")
    func oneBarIsAChart() async {
        let api = ScriptedKlineAPI()
        api.answer([candle(0)])
        let model = make(api)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        #expect(model.candles.count == 1)
        #expect(model.note == nil)
        model.setOpen(false)
    }

    @Test("重复展开不会多开一个轮询")
    func openingTwiceIsOneLoop() async {
        let clock = ManualClock()
        let (model, api) = await opened(last: 99, clock: clock)
        model.setOpen(true)
        #expect(await clock.waitForSleepers(1))
        #expect(clock.sleeperCount == 1)
        #expect(api.calls.count == 1)
        model.setOpen(false)
    }

    // MARK: 轮询

    @Test("展开着每 5 秒读一次，只读最后一根起的几根并并进去")
    func pollsEveryFiveSeconds() async {
        let clock = ManualClock()
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        api.answer(candles(99, 100))
        let model = make(api, clock: clock)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(4))
        #expect(api.calls.count == 1)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.calls.count == 2 })
        #expect(api.calls[1] == .init(interval: .minutes15, from: candle(99).openTime))
        #expect(await eventually { model.candles.count == 101 })
        #expect(model.averages.allSatisfy { $0.count == 101 })
        model.setOpen(false)
    }

    @Test("轮询间隔是 5 秒")
    func pollInterval() {
        #expect(BinanceChartModel.pollInterval == .seconds(5))
    }

    @Test("收起就停：计时器撤掉，之后再久也不读")
    func closingStopsPolling() async {
        let clock = ManualClock()
        let (model, api) = await opened(last: 99, clock: clock)
        #expect(await clock.waitForSleepers(1))
        model.setOpen(false)
        #expect(!model.isOpen)
        #expect(await eventually { clock.sleeperCount == 0 })
        await clock.advance(by: .seconds(60))
        #expect(api.calls.count == 1)
    }

    @Test("收起之后才回来的读取不采用，但读到的留在内存里：再展开时马上就有")
    func lateAnswerAfterClosing() async {
        let (model, api) = await opened(last: 99)
        api.answer(candles(99, 105))
        let hold = api.hold(call: 2)
        let late = Task { await model.load() }
        #expect(await eventually { hold.count == 1 })
        model.setOpen(false)
        hold.release()
        await late.value
        #expect(model.candles == candles(0, 99))
        #expect(model.failure.isEmpty)
        model.setOpen(true)
        #expect(model.candles == candles(0, 105))
        #expect(model.isLoaded)
        model.setOpen(false)
    }

    @Test("收起再展开：先拿读过的画，位置、选中与失败回到初始，只补最新几根")
    func reopeningShowsKeptCandles() async {
        let (model, api) = await opened(last: 139)
        model.pan(to: 20)
        model.beginCrosshairHold()
        model.placeCrosshair(slot: 5, price: 640)
        model.setOpen(false)
        api.answer(candles(139, 140))
        model.setOpen(true)
        #expect(model.candles == candles(0, 139))
        #expect(model.isLoaded)
        #expect(model.offset == 0)
        #expect(model.selectedOpenTime == nil)
        #expect(await eventually { api.calls.count == 2 })
        #expect(api.calls[1] == .init(interval: .minutes15, from: candle(139).openTime))
        #expect(await eventually { model.candles.count == 141 })
        model.setOpen(false)
    }

    @Test("进后台不读，回到前台立刻补读一次")
    func pausingInTheBackground() async {
        let clock = ManualClock()
        let (model, api) = await opened(last: 99, clock: clock)
        #expect(await clock.waitForSleepers(1))
        model.pause()
        await clock.advance(by: .seconds(30))
        #expect(api.calls.count == 1)
        model.resume()
        #expect(await eventually { api.calls.count == 2 })
        model.setOpen(false)
    }

    @Test("图没有展开时，进后台与回前台什么也不做")
    func pauseAndResumeWhileClosed() {
        let api = ScriptedKlineAPI()
        let model = make(api)
        model.pause()
        model.resume()
        #expect(api.calls.isEmpty)
    }

    @Test("图被释放时轮询跟着停")
    func releasingTheModelStopsPolling() async {
        let clock = ManualClock()
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        var model: BinanceChartModel? = make(api, clock: clock)
        model?.setOpen(true)
        #expect(await eventually { model?.isLoaded == true })
        #expect(await clock.waitForSleepers(1))
        model = nil
        #expect(await eventually { clock.sleeperCount == 0 })
    }

    // MARK: 换周期

    @Test("换周期：先拿读过的画（没读过就空着），位置与选中回到初始，立刻读新周期")
    func switchingInterval() async {
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        api.answer(candles(200, 260), interval: "4h")
        api.answer(candles(99, 99))
        let model = make(api)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        model.pan(to: 10)
        model.beginCrosshairHold()
        model.placeCrosshair(slot: 5, price: 640)

        model.choose(.hours4)
        #expect(model.interval == .hours4)
        #expect(model.candles.isEmpty)
        #expect(!model.isLoaded)
        #expect(model.offset == 0)
        #expect(model.selectedOpenTime == nil)
        #expect(model.note == BinanceMessages.klineLoading)
        #expect(await eventually { model.isLoaded })
        #expect(model.candles == candles(200, 260))
        #expect(api.calls[1] == .init(interval: .hours4, from: nil))

        model.choose(.minutes15)
        #expect(model.candles == candles(0, 99))
        #expect(model.isLoaded)
        #expect(await eventually { api.calls.count == 3 })
        #expect(api.calls[2] == .init(interval: .minutes15, from: candle(99).openTime))
        model.setOpen(false)
    }

    @Test("换周期时，上一个周期的失败原因不带过来")
    func failureDoesNotFollowTheInterval() async {
        let api = ScriptedKlineAPI()
        api.fail(cloudDown)
        api.answer(candles(200, 260), interval: "4h")
        let model = make(api)
        model.setOpen(true)
        #expect(await eventually { !model.failure.isEmpty })
        model.choose(.hours4)
        #expect(model.failure.isEmpty)
        #expect(await eventually { model.isLoaded })
        #expect(model.failure.isEmpty)
        model.setOpen(false)
    }

    @Test("换周期之后，上一个周期晚到的读取不采用")
    func lateAnswerOfAnotherInterval() async {
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        api.answer(candles(200, 260), interval: "4h")
        let hold = api.hold(call: 1)
        let model = make(api)
        model.setOpen(true)
        #expect(await eventually { hold.count == 1 })
        model.choose(.hours4)
        #expect(await eventually { model.isLoaded })
        hold.release()
        // 让被放行的那次有机会跑完。
        for _ in 0..<20 { await Task.yield() }
        #expect(model.interval == .hours4)
        #expect(model.candles == candles(200, 260))
        model.setOpen(false)
    }

    @Test("读取在换周期的同一刻回来：新周期的读取还没发出来，旧周期的 K 线也不能落到新周期的图上")
    func answerArrivingInTheSameTurnAsTheSwitch() async {
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        api.answer(candles(200, 260), interval: "4h")
        let first = api.hold(call: 1)
        let second = api.hold(call: 2)
        let model = make(api)
        model.setOpen(true)
        #expect(await eventually { first.count == 1 })
        // 放行与换周期紧挨着：旧的读取先被调度，那时新周期的读取还没开始，也就还没让旧的作废。
        first.release()
        model.choose(.hours4)
        #expect(await eventually { second.count == 1 })
        #expect(model.candles.isEmpty)
        #expect(!model.isLoaded)
        second.release()
        #expect(await eventually { model.isLoaded })
        #expect(model.candles == candles(200, 260))
        model.setOpen(false)
    }

    @Test("换周期不留下旧周期的计时器：同一时刻只有一个轮询在数")
    func switchingLeavesOneTimer() async {
        let clock = ManualClock()
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        api.answer(candles(200, 260), interval: "4h")
        let model = make(api, clock: clock)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        #expect(await clock.waitForSleepers(1))
        model.choose(.hours4)
        #expect(await eventually { model.candles == candles(200, 260) })
        #expect(await eventually { clock.sleeperCount == 1 })
        model.setOpen(false)
    }

    @Test("收起着换周期：只记下，不读；展开才读这个周期。同一个周期再选什么也不做")
    func switchingWhileClosed() async {
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 9), interval: "4h")
        let model = make(api)
        model.choose(.hours4)
        model.choose(.hours4)
        #expect(model.interval == .hours4)
        #expect(api.calls.isEmpty)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        #expect(api.calls == [.init(interval: .hours4, from: nil)])
        model.setOpen(false)
    }

    // MARK: 读失败

    @Test("读失败：图上的东西原样留着，原因写在图下面并说会自动重试；下一次读到就好了")
    func failureKeepsThePicture() async {
        let clock = ManualClock()
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        api.fail(cloudDown)
        api.answer(candles(99, 101))
        let model = make(api, clock: clock)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(5))
        #expect(await eventually { !model.failure.isEmpty })
        #expect(model.failure == "云服务暂时没有回应")
        #expect(model.failureText == "K 线暂时读不到：云服务暂时没有回应；每隔几秒会自动重试。")
        #expect(model.candles == candles(0, 99))
        #expect(model.note == nil)

        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(5))
        #expect(await eventually { model.candles.count == 102 })
        #expect(model.failure.isEmpty)
        #expect(model.failureText == nil)
        model.setOpen(false)
    }

    @Test("第一次读就失败：图的位置不写字，原因在图下面；自己会再试，读到就好了")
    func firstReadFails() async {
        let clock = ManualClock()
        let api = ScriptedKlineAPI()
        api.fail(cloudDown)
        api.answer(candles(0, 99))
        let model = make(api, clock: clock)
        model.setOpen(true)
        #expect(await eventually { !model.failure.isEmpty })
        #expect(model.note == nil)
        #expect(!model.isLoaded)
        #expect(model.failureText != nil)
        #expect(model.frame.bars.isEmpty)

        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(5))
        #expect(await eventually { model.isLoaded })
        #expect(model.failure.isEmpty)
        #expect(model.candles.count == 100)
        model.setOpen(false)
    }

    @Test("读失败而不是服务器的话：用兜底文案，不把内部细节讲给用户")
    func unknownErrorsUseTheFallback() async {
        struct Boom: Error {}
        let model = BinanceChartModel(api: ThrowingKlineAPI(error: Boom()), clock: ManualClock())
        model.bind(symbol: "BTCUSDT")
        model.setOpen(true)
        #expect(await eventually { !model.failure.isEmpty })
        #expect(model.failure == BinanceMessages.klineReadFailed)
        model.setOpen(false)
    }

    @Test("取消不是失败")
    func cancellationIsNotAFailure() async {
        let clock = ManualClock()
        let model = BinanceChartModel(api: ThrowingKlineAPI(error: CancellationError()), clock: clock)
        model.setOpen(true)
        // 这一次读收了场、计时器挂上了，就是读完了。
        #expect(await clock.waitForSleepers(1))
        #expect(model.failure.isEmpty)
        #expect(model.failureText == nil)
        model.setOpen(false)
    }

    @Test("换合约之后，上一份合约慢到的读取不会画进新合约")
    func staleSymbolReadIsIgnored() async {
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        let hold = api.hold(call: 1)
        let model = BinanceChartModel(api: api, clock: ManualClock())
        model.bind(symbol: "QQQUSDT")
        model.setOpen(true)
        #expect(await eventually { hold.count == 1 })
        model.bind(symbol: "BTCUSDT")
        api.answer((0...49).map { candle($0, close: 96_500 + Double($0)) })
        hold.release()
        await model.load()
        #expect(model.candles.last?.close ?? 0 > 90_000)
        model.setOpen(false)
    }

    @Test("晚发的读取先回来：更早发出的那次后回来，成功失败都不采用")
    func onlyTheLatestReadCounts() async {
        let clock = ManualClock()
        let api = ScriptedKlineAPI()
        api.fail(cloudDown)
        api.answer(candles(0, 99))
        let hold = api.hold(call: 1)
        let model = make(api, clock: clock)
        model.setOpen(true)
        #expect(await eventually { hold.count == 1 })
        await model.load()
        #expect(model.candles == candles(0, 99))
        hold.release()
        // 第 1 次收场之后轮询才挂上计时器。
        #expect(await clock.waitForSleepers(1))
        #expect(model.failure.isEmpty)
        #expect(model.candles == candles(0, 99))
        model.setOpen(false)
    }

    // MARK: 翻动与点选

    @Test("往回翻：收进能翻到的范围，随时能回到最新")
    func panning() async {
        let (model, _) = await opened()
        #expect(!model.canShowLatest)
        model.pan(to: 1)
        #expect(model.canShowLatest)
        model.pan(to: 10)
        #expect(model.offset == 10)
        #expect(model.canShowLatest)
        model.pan(to: 15)
        #expect(model.offset == 15)
        model.pan(to: 1_000)
        #expect(model.offset == 80)
        model.pan(to: -1_000)
        #expect(model.offset == 0)
        #expect(!model.canShowLatest)
        model.pan(to: 30)
        model.showLatest()
        #expect(model.offset == 0)
        model.setOpen(false)
    }

    @Test("翻动之后图是整屏平移：新的一屏就是更早的那些根")
    func frameFollowsTheOffset() async {
        let (model, _) = await opened()
        model.pan(to: 20)
        #expect(model.frame.bars.first?.candle == candle(60))
        #expect(model.frame.bars.count == 63)
        model.setOpen(false)
    }

    @Test("长按落点：选中的那一格就是那一根；右边空着的格子与非有限价格不收")
    func placingCrosshair() async {
        let list = candles(0, 139)
        let (model, _) = await opened()
        model.beginCrosshairHold()
        #expect(model.isCrosshairHeld)
        model.placeCrosshair(slot: 0, price: 640)
        #expect(model.selectedOpenTime == list[80].openTime)
        #expect(model.crosshairPrice == 640)
        #expect(model.readout?.bar == BinanceKlineFormat.bar(list[80], interval: .minutes15))
        model.placeCrosshair(slot: 59, price: 642)
        #expect(model.selectedOpenTime == list[139].openTime)
        #expect(model.crosshairPrice == 642)
        for empty in [60, 62, 63, -1] {
            model.placeCrosshair(slot: empty, price: 650)
            #expect(model.selectedOpenTime == list[139].openTime, "\(empty)")
            #expect(model.crosshairPrice == 642, "\(empty)")
        }
        model.placeCrosshair(slot: 3, price: .nan)
        #expect(model.selectedOpenTime == list[139].openTime)
        #expect(model.crosshairPrice == 642)
        model.cancelCrosshairHold()
        #expect(model.selectedOpenTime == nil)
        #expect(model.crosshairPrice == nil)
        #expect(!model.isCrosshairHeld)
        #expect(model.readout?.bar == BinanceKlineFormat.bar(list[139], interval: .minutes15))
        model.setOpen(false)
    }

    @Test("十字线显示着不能翻图，隐藏后才能左右滑")
    func crosshairBlocksPanUntilHidden() async {
        let (model, _) = await opened()
        model.beginCrosshairHold()
        model.placeCrosshair(slot: 3, price: 640)
        model.pan(to: 5)
        #expect(model.offset == 0, "十字线显示着时横向拖动不翻图")
        #expect(model.selectedOpenTime != nil)
        #expect(model.crosshairPrice == 640)
        model.endCrosshairHold()
        #expect(!model.isCrosshairHeld)
        model.pan(to: 5)
        #expect(model.offset == 0, "松手后还在 1 秒里，也不能翻图")
        model.cancelCrosshairHold()
        model.pan(to: 5)
        #expect(model.offset == 5)
        model.pan(to: 0)
        #expect(model.offset == 0)
        model.setOpen(false)
    }

    @Test("长按触发后跟手换格换价；松手后正好 1 秒才隐藏")
    func crosshairHidesOneSecondAfterRelease() async {
        let clock = ManualClock()
        let (model, _) = await opened(clock: clock)
        #expect(BinanceChartModel.crosshairLinger == .seconds(1))
        #expect(await clock.waitForSleepers(1))
        let list = model.candles
        model.beginCrosshairHold()
        model.placeCrosshair(slot: 3, price: 640.5)
        #expect(model.selectedOpenTime == list[80 + 3].openTime)
        #expect(model.crosshairPrice == 640.5)
        model.placeCrosshair(slot: 4, price: 641)
        #expect(model.selectedOpenTime == list[80 + 4].openTime)
        #expect(model.crosshairPrice == 641)
        model.endCrosshairHold()
        #expect(!model.isCrosshairHeld)
        #expect(await clock.waitForSleepers(2))
        await clock.advance(by: .milliseconds(999))
        #expect(model.selectedOpenTime != nil, "松手后不到 1 秒还留着")
        #expect(model.crosshairPrice == 641)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { model.selectedOpenTime == nil && model.crosshairPrice == nil })
        #expect(await eventually { clock.sleeperCount == 1 })
        model.setOpen(false)
    }

    @Test("松手后的 1 秒里重新长按：旧计时撤掉，十字线接着跟手")
    func retriggerCancelsHide() async {
        let clock = ManualClock()
        let (model, _) = await opened(clock: clock)
        #expect(await clock.waitForSleepers(1))
        model.beginCrosshairHold()
        model.placeCrosshair(slot: 3, price: 640)
        model.endCrosshairHold()
        #expect(await clock.waitForSleepers(2))
        await clock.advance(by: .milliseconds(700))
        model.beginCrosshairHold()
        model.placeCrosshair(slot: 4, price: 641)
        #expect(await eventually { clock.sleeperCount == 1 })
        await clock.advance(by: .milliseconds(600))
        #expect(model.selectedOpenTime != nil, "旧计时已经撤掉，不会在松手 1 秒时隐藏")
        #expect(model.crosshairPrice == 641)
        #expect(model.isCrosshairHeld)
        model.endCrosshairHold()
        #expect(await clock.waitForSleepers(2))
        await clock.advance(by: .milliseconds(1_000))
        #expect(await eventually { model.selectedOpenTime == nil && model.crosshairPrice == nil })
        model.setOpen(false)
    }

    @Test("长按被系统打断：立刻收起，不留计时")
    func cancelHidesImmediately() async {
        let clock = ManualClock()
        let (model, _) = await opened(clock: clock)
        #expect(await clock.waitForSleepers(1))
        model.beginCrosshairHold()
        model.placeCrosshair(slot: 3, price: 640)
        model.endCrosshairHold()
        #expect(await clock.waitForSleepers(2))
        model.cancelCrosshairHold()
        #expect(!model.isCrosshairHeld)
        #expect(model.selectedOpenTime == nil)
        #expect(model.crosshairPrice == nil)
        #expect(await eventually { clock.sleeperCount == 1 })
        await clock.advance(by: .seconds(2))
        #expect(model.selectedOpenTime == nil)
        model.setOpen(false)
    }

    @Test("收起弹层或换周期：十字线与待隐藏的计时一起清掉")
    func closingOrSwitchingClearsCrosshair() async {
        let clock = ManualClock()
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        api.answer(candles(200, 260), interval: "4h")
        let model = make(api, clock: clock)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        #expect(await clock.waitForSleepers(1))
        model.beginCrosshairHold()
        model.placeCrosshair(slot: 3, price: 640)
        model.endCrosshairHold()
        #expect(await clock.waitForSleepers(2))
        model.choose(.hours4)
        #expect(model.selectedOpenTime == nil)
        #expect(model.crosshairPrice == nil)
        #expect(!model.isCrosshairHeld)
        #expect(await eventually { clock.sleeperCount == 1 })
        model.beginCrosshairHold()
        model.placeCrosshair(slot: 2, price: 650)
        model.endCrosshairHold()
        #expect(await clock.waitForSleepers(2))
        model.setOpen(false)
        #expect(model.selectedOpenTime == nil)
        #expect(model.crosshairPrice == nil)
        #expect(!model.isCrosshairHeld)
        #expect(await eventually { clock.sleeperCount == 0 })
    }

    @Test("回到最新：收起十字线再翻回最新")
    func showLatestClearsCrosshair() async {
        let (model, _) = await opened()
        model.pan(to: 20)
        model.beginCrosshairHold()
        model.placeCrosshair(slot: 3, price: 640)
        model.endCrosshairHold()
        model.showLatest()
        #expect(model.offset == 0)
        #expect(model.selectedOpenTime == nil)
        #expect(model.crosshairPrice == nil)
        model.setOpen(false)
    }

    // MARK: 新数据来了以后

    @Test("往回翻着看：新读到的 K 线不把图推走；贴着最新就跟着最新")
    func appendedBarsDoNotMoveTheView() async {
        let clock = ManualClock()
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 139))
        api.answer(candles(139, 141))
        api.answer(candles(141, 142))
        let model = make(api, clock: clock)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        model.pan(to: 20)
        let edge = model.frame.bars.last?.candle
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(5))
        #expect(await eventually { model.candles.count == 142 })
        #expect(model.offset == 22)
        #expect(model.frame.bars.last?.candle == edge)

        model.showLatest()
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(5))
        #expect(await eventually { model.candles.count == 143 })
        #expect(model.offset == 0)
        #expect(model.frame.bars.last?.candle == candle(142))
        model.setOpen(false)
    }

    @Test("读到的和手上一样：什么都不动，点选也留着")
    func unchangedPollChangesNothing() async {
        let clock = ManualClock()
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 139))
        api.answer([candle(139)])
        let model = make(api, clock: clock)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        model.beginCrosshairHold()
        model.placeCrosshair(slot: 3, price: 640)
        let selected = model.selectedOpenTime
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(5))
        #expect(await eventually { api.calls.count == 2 })
        // 第 2 次收场、计时器重新挂上，才算读完。
        #expect(await clock.waitForSleepers(1))
        #expect(model.candles == candles(0, 139))
        #expect(model.selectedOpenTime == selected)
        #expect(model.crosshairPrice == 640)
        #expect(model.isCrosshairHeld)
        model.setOpen(false)
    }

    // MARK: 顶部的价格

    @Test("顶部的最新价叠到最后一根上：收盘价、最高与均线都跟着它，读数也是它；前面的 K 线不动")
    func livePriceIsOverlaid() async {
        let (model, _) = await opened(last: 99)
        let latest = candle(99)

        model.setLive(BinanceLiveQuote(last: 700, observedAt: latest.openTime + 1_000))

        #expect(model.candles.last?.close == 700)
        #expect(model.candles.last?.high == 700)
        #expect(model.candles.last?.low == latest.low)
        #expect(Array(model.candles.dropLast()) == candles(0, 98))
        let closes = model.candles.map(\.close)
        for (index, line) in BinanceEMALine.allCases.enumerated() {
            #expect(model.averages[index] == BinanceEMA.series(closes, period: line.period), "\(line.name)")
        }
        #expect(model.readout?.bar == BinanceKlineFormat.bar(model.candles[99], interval: .minutes15))
        model.setOpen(false)
    }

    @Test("顶部的价格变了图跟着变；没有行情（nil）时回到读到的原样")
    func livePriceFollowsAndClears() async {
        let (model, _) = await opened(last: 99)
        let latest = candle(99)

        model.setLive(BinanceLiveQuote(last: 650, observedAt: latest.openTime + 1_000))
        #expect(model.candles.last?.close == 650)
        model.setLive(BinanceLiveQuote(last: 640, observedAt: latest.openTime + 2_000))
        #expect(model.candles.last?.close == 640)
        model.setLive(nil)
        #expect(model.candles == candles(0, 99))
        model.setOpen(false)
    }

    @Test("图收起着时记下的价格，展开时就叠上：不用等第一次读取")
    func livePriceIsKeptWhileClosed() async {
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        let model = make(api)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        model.setOpen(false)

        model.setLive(BinanceLiveQuote(last: 700, observedAt: candle(99).openTime + 1_000))
        model.setOpen(true)

        #expect(model.candles.last?.close == 700)
        model.setOpen(false)
    }

    @Test("轮询读到新的一根：顶部的价格属于上一根，不会画进新的这一根里")
    func livePriceStaysOnItsOwnCandle() async {
        let clock = ManualClock()
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        api.answer(candles(99, 100))
        let model = make(api, clock: clock)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        model.setLive(BinanceLiveQuote(last: 700, observedAt: candle(99).openTime + 1_000))
        #expect(model.candles.last?.close == 700)

        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(5))
        #expect(await eventually { model.candles.count == 101 })

        #expect(model.candles[99] == candle(99))
        #expect(model.candles[100] == candle(100))
        model.setOpen(false)
    }

    @Test("价格叠上之后，读到的和手上一样也不会把叠上的价格冲掉")
    func unchangedPollKeepsTheLivePrice() async {
        let clock = ManualClock()
        let api = ScriptedKlineAPI()
        api.answer(candles(0, 99))
        api.answer([candle(99)])
        let model = make(api, clock: clock)
        model.setOpen(true)
        #expect(await eventually { model.isLoaded })
        model.setLive(BinanceLiveQuote(last: 700, observedAt: candle(99).openTime + 1_000))

        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(5))
        #expect(await eventually { api.calls.count == 2 })
        #expect(await clock.waitForSleepers(1))

        #expect(model.candles.last?.close == 700)
        model.setOpen(false)
    }
}
