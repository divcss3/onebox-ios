import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

/// 日历的历史对齐 Web 的 `BinanceView.vue`：每分钟读一次；读不到（或账本还没开始）就留着上一份、不打扰别的；
/// 并发读取只认最后发出的那一个；累计盈亏变了立刻重读，第一次见到的不算「变」。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BinanceHistoryModelTests {
    private func make(_ api: ScriptedHistoryAPI, clock: ManualClock = ManualClock()) -> BinanceHistoryModel {
        BinanceHistoryModel(api: api, clock: clock)
    }

    private func reply(_ history: BinanceHistory?) -> BinanceHistoryReply { BinanceHistoryReply(history: history) }

    // MARK: 读

    @Test("读到之前什么都没有，也没有发过请求")
    func nothingBeforeTheFirstRead() {
        let api = ScriptedHistoryAPI()
        let model = make(api)
        #expect(model.history == nil)
        #expect(api.calls == 0)
    }

    @Test("读到了：历史就在手里，接口只问了一次")
    func loads() async {
        let api = ScriptedHistoryAPI()
        let history = makeHistory(days: [makeDay("2026-11-02", 3.5)])
        api.answer = { .success(BinanceHistoryReply(history: history)) }
        let model = make(api)
        await model.load()
        #expect(model.history == history)
        #expect(api.calls == 1)
    }

    @Test("每分钟读一次：开始就读，差一秒不读，到点再读")
    func readsEveryMinute() async {
        let clock = ManualClock()
        let api = ScriptedHistoryAPI()
        let model = make(api, clock: clock)
        model.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .seconds(59))
        #expect(api.calls == 1)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.calls == 2 })
        model.stop()
    }

    @Test("轮询的间隔是 60 秒，与 Web 的 HISTORY_MS 一致")
    func theIntervalIsSixtySeconds() {
        #expect(BinanceHistoryModel.interval == .seconds(60))
    }

    // MARK: 读不到

    @Test("第一次就读不到：还是没有历史，没有崩；下一次读到就有了")
    func firstFailure() async {
        let api = ScriptedHistoryAPI()
        api.answer = { .failure(binanceFailure) }
        let model = make(api)
        await model.load()
        #expect(model.history == nil)

        let history = makeHistory(days: [makeDay("2026-11-02", 3.5)])
        api.answer = { .success(BinanceHistoryReply(history: history)) }
        await model.load()
        #expect(model.history == history)
    }

    @Test("读不到时留着上一份")
    func failureKeepsThePreviousHistory() async {
        let api = ScriptedHistoryAPI()
        let first = makeHistory(days: [makeDay("2026-11-02", 3.5)])
        api.answer = { .success(BinanceHistoryReply(history: first)) }
        let model = make(api)
        await model.load()

        api.answer = { .failure(binanceFailure) }
        await model.load()
        #expect(model.history == first)
    }

    @Test("账本还没开始记账（history 为 null）：一直是没有；已经有的不撤掉")
    func aNullHistoryNeverErasesWhatIsThere() async {
        let api = ScriptedHistoryAPI()
        api.answer = { .success(BinanceHistoryReply(history: nil)) }
        let model = make(api)
        await model.load()
        #expect(model.history == nil)

        let history = makeHistory(days: [makeDay("2026-11-02", 3.5)])
        api.answer = { .success(BinanceHistoryReply(history: history)) }
        await model.load()
        api.answer = { .success(BinanceHistoryReply(history: nil)) }
        await model.load()
        #expect(model.history == history)
    }

    @Test("新读到的盖掉旧的：日历要的是最新的流水")
    func aNewerHistoryReplacesTheOlder() async {
        let api = ScriptedHistoryAPI()
        let older = makeHistory(days: [makeDay("2026-11-02", 3.5)])
        let newer = makeHistory(days: [makeDay("2026-11-02", 3.5), makeDay("2026-11-03", 1)])
        api.answer = { .success(BinanceHistoryReply(history: older)) }
        let model = make(api)
        await model.load()
        api.answer = { .success(BinanceHistoryReply(history: newer)) }
        await model.load()
        #expect(model.history == newer)
    }

    // MARK: 并发与取消

    @Test("两次读取重叠时只认最后发出的那一次：先发出的旧答案晚到，不盖掉新的")
    func theNewestReadWins() async {
        let api = ScriptedHistoryAPI()
        let older = makeHistory(today: "2026-11-23")
        let newer = makeHistory(today: "2026-11-24")
        api.answer = { [unowned api] in .success(BinanceHistoryReply(history: api.calls == 1 ? older : newer)) }
        api.firstCallHold.isOn = true
        let model = make(api)

        let first = Task { await model.load() }
        #expect(await eventually { api.firstCallHold.count == 1 })
        await model.load()
        #expect(model.history?.today == "2026-11-24")

        api.firstCallHold.release()
        await first.value
        #expect(model.history?.today == "2026-11-24")
        #expect(api.calls == 2)
    }

    @Test("读取被取消（离开页面时）不是失败，也不会把已有的历史弄丢")
    func cancellationKeepsWhatIsThere() async {
        let api = ScriptedHistoryAPI()
        api.throwsCancellation = true
        let model = make(api)
        await model.load()
        #expect(model.history == nil)

        api.throwsCancellation = false
        await model.load()
        let history = model.history
        #expect(history != nil)
        api.throwsCancellation = true
        await model.load()
        #expect(model.history == history)
    }

    @Test("任务已被取消、请求却照常回来了：这份结果不要（页面已经走了）")
    func aCancelledTaskDoesNotApplyItsAnswer() async {
        let api = ScriptedHistoryAPI()
        api.hold.isOn = true
        let model = make(api)

        let task = Task { await model.load() }
        #expect(await eventually { api.hold.count == 1 })
        task.cancel()
        api.hold.release()
        await task.value
        #expect(model.history == nil)
    }

    // MARK: 开始、暂停与刷新

    @Test("开始是幂等的：页面再出现一次不会多开一路轮询")
    func startIsIdempotent() async {
        let clock = ManualClock()
        let api = ScriptedHistoryAPI()
        let model = make(api, clock: clock)
        model.start()
        model.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))
        #expect(clock.sleeperCount == 1)
        model.stop()
    }

    @Test("进了后台不轮询，回到前台立刻补读一次")
    func pausesInTheBackground() async {
        let clock = ManualClock()
        let api = ScriptedHistoryAPI()
        let model = make(api, clock: clock)
        model.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))

        model.pause()
        await clock.advance(by: .seconds(600))
        #expect(api.calls == 1)

        model.resume()
        #expect(await eventually { api.calls == 2 })
        model.stop()
    }

    @Test("停了就不再读；停了再开始重新轮询")
    func stopAndStartAgain() async {
        let api = ScriptedHistoryAPI()
        let model = make(api)
        model.start()
        #expect(await eventually { api.calls == 1 })
        model.stop()
        model.start()
        #expect(await eventually { api.calls == 2 })
        model.stop()
    }

    @Test("重试并入正在跑的那次读取，不多发一个请求")
    func refreshJoinsTheReadInFlight() async {
        let api = ScriptedHistoryAPI()
        api.hold.isOn = true
        let model = make(api)
        model.start()
        #expect(await eventually { api.hold.count == 1 })

        let refresh = Task { await model.refresh() }
        // 并入的话不会有第二个请求；另发一个的话它也会停在闸前，给它一小会儿露出来。
        #expect(await eventually(timeout: .milliseconds(200)) { api.calls > 1 } == false)
        api.hold.release()
        await refresh.value
        #expect(api.calls == 1)
        #expect(model.history != nil)
        model.stop()
    }

    @Test("没开始轮询时重试也读：直接读一次")
    func refreshWithoutPolling() async {
        let api = ScriptedHistoryAPI()
        let model = make(api)
        await model.refresh()
        #expect(api.calls == 1)
        #expect(model.history != nil)
    }

    // MARK: 累计盈亏变了

    @Test("第一次见到累计盈亏不算「变」：那时日历自己也在第一次读取")
    func theFirstTotalIsNotAChange() async {
        let api = ScriptedHistoryAPI()
        let model = make(api)
        model.noteTotal(12.5)
        #expect(await eventually(timeout: .milliseconds(200)) { api.calls > 0 } == false)
    }

    @Test("没变不重读")
    func anUnchangedTotalDoesNotRead() async {
        let api = ScriptedHistoryAPI()
        let model = make(api)
        model.noteTotal(12.5)
        model.noteTotal(12.5)
        model.noteTotal(12.5)
        #expect(await eventually(timeout: .milliseconds(200)) { api.calls > 0 } == false)
    }

    @Test("变了立刻重读，不等下一个轮询")
    func aChangedTotalReadsAtOnce() async {
        let api = ScriptedHistoryAPI()
        let model = make(api)
        model.noteTotal(12.5)
        model.noteTotal(20)
        #expect(await eventually { api.calls == 1 })
        #expect(await eventually { model.history != nil })
    }

    @Test("每变一次读一次，变回原来的数也算变")
    func everyChangeReadsOnce() async {
        let api = ScriptedHistoryAPI()
        let model = make(api)
        model.noteTotal(10)
        model.noteTotal(12)
        #expect(await eventually { api.calls == 1 })
        model.noteTotal(10)
        #expect(await eventually { api.calls == 2 })
        model.noteTotal(10)
        #expect(await eventually(timeout: .milliseconds(200)) { api.calls > 2 } == false)
    }

    @Test("轮询在跑时累计盈亏变了：补读一次，不多出一路计时")
    func aChangedTotalWhilePolling() async {
        let clock = ManualClock()
        let api = ScriptedHistoryAPI()
        let model = make(api, clock: clock)
        model.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))

        model.noteTotal(1)
        model.noteTotal(2)
        #expect(await eventually { api.calls == 2 })
        #expect(await clock.waitForSleepers(1))
        #expect(clock.sleeperCount == 1)
        model.stop()
    }
}
