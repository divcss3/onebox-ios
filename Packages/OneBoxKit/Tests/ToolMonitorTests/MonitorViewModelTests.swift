import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// 读取、换范围与轮询，逐条对应 Web 的 `MonitorView.test.ts`。
/// 时限是兜底：这里的假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MonitorViewModelTests {
    private let zone = TimeZone(identifier: "Asia/Shanghai")!

    private func make(_ api: ScriptedMonitorAPI, clock: ManualClock = ManualClock()) -> MonitorViewModel {
        MonitorViewModel(api: api, clock: clock, timeZone: zone)
    }

    /// cpuTotal 是第一张图的第一条线：总使用率。
    private func cpuTotal(_ vm: MonitorViewModel) -> [Double?] {
        vm.trends.first?.series.first?.values ?? []
    }

    private func moment(_ seconds: Int, _ range: HistoryRange = .live) -> String {
        MonitorFormat.moment(seconds, range: range, timeZone: zone)
    }

    /// 让后续的历史请求回一个点：时刻往后一秒，CPU 是 `cpu`。
    private func serveOnePoint(_ api: ScriptedMonitorAPI, cpu: Double, now: Int = monitorNow + 1) {
        api.historyAnswer = { range, _ in
            .success(makeHistory(range, now: now, count: 1, cpu: { _ in cpu }))
        }
    }

    // MARK: 第一次读之前与读失败

    @Test("读到之前什么都没有：没有读数、没有历史、没有失败，也不画图")
    func nothingBeforeTheFirstRead() {
        let vm = make(ScriptedMonitorAPI())
        #expect(vm.snapshot == nil)
        #expect(!vm.hasSnapshot)
        #expect(!vm.hasHistory)
        #expect(vm.failure == "")
        #expect(vm.trends.isEmpty)
        #expect(vm.labels.isEmpty)
        #expect(vm.range == .live)
    }

    @Test("第一次读：读数与历史都到位，没有失败")
    func firstReadFillsBoth() async {
        let api = ScriptedMonitorAPI()
        let vm = make(api)
        await vm.load()
        #expect(vm.snapshot == sampleSnapshot)
        #expect(vm.hasSnapshot)
        #expect(vm.hasHistory)
        #expect(vm.failure == "")
        #expect(api.historyRequests == [.init(range: .live, since: nil)])
    }

    @Test("第一次就失败：写下服务器的原话，什么都没有；重试读到后清掉失败")
    func firstReadFailureThenRetry() async {
        let api = ScriptedMonitorAPI()
        api.snapshots = [.failure(networkDown), .success(sampleSnapshot)]
        api.historyFailure = networkDown
        let vm = make(api)
        await vm.load()
        #expect(vm.failure == "网络连接失败，请检查网络后重试")
        #expect(vm.snapshot == nil)
        #expect(!vm.hasHistory)

        api.historyFailure = nil
        await vm.refresh()
        #expect(vm.failure == "")
        #expect(vm.snapshot == sampleSnapshot)
        #expect(vm.hasHistory)
    }

    @Test("读数到了而历史读不到：读数照常显示，失败原因是历史的")
    func figuresShowWhenOnlyTheHistoryFails() async {
        let api = ScriptedMonitorAPI()
        api.historyFailure = networkDown
        let vm = make(api)
        await vm.load()
        #expect(vm.snapshot == sampleSnapshot)
        #expect(!vm.hasHistory)
        #expect(vm.failure == "网络连接失败，请检查网络后重试")
    }

    @Test("历史到了而读数读不到：曲线照常显示")
    func historyShowsWhenOnlyTheSnapshotFails() async {
        let api = ScriptedMonitorAPI()
        api.snapshots = [.failure(ApiError(status: 502, message: "服务暂时不可用（HTTP 502）"))]
        let vm = make(api)
        await vm.load()
        #expect(vm.snapshot == nil)
        #expect(vm.hasHistory)
        #expect(vm.failure == "服务暂时不可用（HTTP 502）")
    }

    @Test("两个都失败时写第一个的原因：按读数、历史的顺序，不看谁先回来")
    func theFirstFailureByOrderIsTheOneShown() async {
        let api = ScriptedMonitorAPI()
        api.snapshots = [.failure(ApiError(status: 502, message: "读数的失败"))]
        api.historyFailure = ApiError(status: 0, message: "历史的失败")
        // 读数停在半路：历史先失败回来，读数后失败回来。
        api.holdSnapshot.isOn = true
        let vm = make(api)
        let read = Task { await vm.load() }
        #expect(await eventually { api.holdSnapshot.count == 1 && api.historyRequests.count == 1 })

        api.holdSnapshot.release()
        await read.value

        #expect(vm.failure == "读数的失败")
    }

    @Test("503（服务器还在采第一批数据）不是永久的失败：下一次读到了就恢复")
    func aWarmingUpServerIsNotPermanent() async {
        let api = ScriptedMonitorAPI()
        api.snapshots = [.failure(ApiError(status: 503, message: "正在采集第一批数据，请稍候")), .success(sampleSnapshot)]
        let vm = make(api)
        await vm.load()
        #expect(vm.failure == "正在采集第一批数据，请稍候")
        #expect(vm.snapshot == nil)

        await vm.load()
        #expect(vm.failure == "")
        #expect(vm.snapshot == sampleSnapshot)
    }

    @Test("之后某次读失败：留着上一次的读数与曲线并记下原因，读到了就恢复")
    func laterFailureKeepsWhatItHasThenRecovers() async {
        let api = ScriptedMonitorAPI()
        let vm = make(api)
        await vm.load()
        let before = cpuTotal(vm)

        api.snapshots = [.failure(ApiError(status: 502, message: "服务暂时不可用（HTTP 502）"))]
        api.historyFailure = ApiError(status: 502, message: "服务暂时不可用（HTTP 502）")
        await vm.load()
        #expect(vm.failure == "服务暂时不可用（HTTP 502）")
        #expect(vm.snapshot == sampleSnapshot, "失败了旧读数照常显示")
        #expect(vm.hasSnapshot)
        #expect(cpuTotal(vm) == before, "失败了旧曲线照常显示")

        api.snapshots = [.success(sampleSnapshot)]
        api.historyFailure = nil
        await vm.load()
        #expect(vm.failure == "")
    }

    @Test("不是服务器说的失败用兜底的话，不把内部的报错原样写出来")
    func aStrayErrorGetsTheFallbackWords() async {
        struct Boom: Error, CustomStringConvertible { let description = "x is not a function" }
        let api = ScriptedMonitorAPI()
        api.strayError = Boom()
        let vm = make(api)
        await vm.load()
        #expect(!vm.failure.isEmpty)
        #expect(!vm.failure.contains("x is not a function"))
    }

    @Test("读取被取消不算失败：请求在取消之后才以失败收场，页面也不写失败")
    func aCancelledReadIsNotAFailure() async {
        let api = ScriptedMonitorAPI()
        let vm = make(api)
        await vm.load()
        // 真实的网络层可能把「请求被取消」翻成自己的错误：让停在半路的请求以失败收场。
        api.snapshots = [.failure(networkDown)]
        api.historyFailure = networkDown
        api.holdSnapshot.isOn = true
        api.holdHistory.isOn = true
        let read = Task { await vm.load() }
        #expect(await eventually { api.holdSnapshot.count == 1 && api.holdHistory.count == 1 })
        read.cancel()
        api.holdSnapshot.release()
        api.holdHistory.release()
        await read.value
        #expect(vm.failure == "")
        #expect(vm.snapshot == sampleSnapshot)
        #expect(vm.hasHistory)
    }

    @Test("接口抛出 CancellationError 而任务并没有被取消：也不算失败，现有内容原样留着")
    func aStrayCancellationErrorIsNotAFailure() async {
        let api = ScriptedMonitorAPI()
        let vm = make(api)
        await vm.load()
        api.throwsCancellation = true
        await vm.load()
        #expect(vm.failure == "")
        #expect(vm.snapshot == sampleSnapshot)
        #expect(vm.hasHistory)
    }

    // MARK: 趋势

    @Test("横轴以服务器的此刻为右端：三百个格子，最后三个点落在最后三格，之前没有读到的是空洞")
    func laysTheReadingsOnATimeAxisEndingAtTheServersNow() async {
        let vm = make(ScriptedMonitorAPI())
        await vm.load()

        #expect(vm.labels.count == 300)
        #expect(vm.labels.last == moment(monitorNow))
        let total = cpuTotal(vm)
        #expect(total.count == 300)
        #expect(Array(total.suffix(4)) == [nil, 10, 20, 30])
        #expect(total.prefix(296).allSatisfy { $0 == nil })
        let axis = vm.trends[0].axis
        #expect(axis.max == 100)
    }

    @Test("第一次要整段实时历史，之后只要比最后一个点更新的")
    func asksForTheWholeLiveRangeThenOnlyWhatIsNewer() async {
        let api = ScriptedMonitorAPI()
        let vm = make(api)
        await vm.load()
        serveOnePoint(api, cpu: 40)
        await vm.load()

        #expect(
            api.historyRequests == [
                .init(range: .live, since: nil),
                .init(range: .live, since: monitorNow),
            ])
    }

    @Test("横轴往前滑，新到的点接在最后")
    func slidesTheAxisAlongAndAddsEachNewPoint() async {
        let api = ScriptedMonitorAPI()
        let vm = make(api)
        await vm.load()
        serveOnePoint(api, cpu: 40)

        await vm.load()

        #expect(vm.labels.last == moment(monitorNow + 1))
        #expect(Array(cpuTotal(vm).suffix(5)) == [nil, 10, 20, 30, 40])
    }

    @Test("增量里重复的点不重复记，也不丢已有的")
    func anIncrementDoesNotDuplicateOrDropPoints() async {
        let api = ScriptedMonitorAPI()
        let vm = make(api)
        await vm.load()
        // 服务器把最后一个点又带了一遍，再加一个新的。
        api.historyAnswer = { range, _ in
            .success(
                makeHistory(range, now: monitorNow + 1, count: 2, cpu: { $0 == 0 ? 30 : 40 }))
        }

        await vm.load()

        #expect(Array(cpuTotal(vm).suffix(5)) == [nil, 10, 20, 30, 40])
        #expect(vm.history?.points.count == 4)
    }

    @Test("滑出窗口的点从历史里去掉：实时范围只留最近 300 秒")
    func pointsThatSlidOutOfTheWindowAreDropped() async {
        let api = ScriptedMonitorAPI()
        let vm = make(api)
        await vm.load()
        #expect(vm.history?.points.map(\.t) == [monitorNow - 2, monitorNow - 1, monitorNow])
        // 页面在后台躺了几分钟，回来时服务器的此刻已经往后走了 400 秒，旧点都在窗口之外。
        api.historyAnswer = { range, _ in
            .success(makeHistory(range, now: monitorNow + 400, count: 1))
        }

        await vm.load()

        #expect(vm.history?.points.map(\.t) == [monitorNow + 400])
    }

    @Test("五张趋势图各画各的曲线：CPU 三条、内存两条叠加、网络、磁盘各两条、负载一条")
    func showsEachOfTheFiveTrendsWithTheSeriesItIsMeantToHave() async {
        let vm = make(ScriptedMonitorAPI())
        await vm.load()

        #expect(
            vm.trends.map { $0.series.map(\.label) } == [
                ["总使用率", "用户态", "内核态"], ["已用", "缓存"], ["下行", "上行"], ["读取", "写入"], ["负载"],
            ])
        #expect(vm.trends.map(\.spec.stacked) == [false, true, false, false, false])
        #expect(vm.trends.map(\.spec.axisRule) == [.percent, .percent, .bytes, .bytes, .automatic])
    }

    @Test("历史还没到的时候不画空图：读数先显示，曲线等历史")
    func trendsWaitForTheHistoryWhileTheFiguresDoNot() async {
        let api = ScriptedMonitorAPI()
        api.holdHistory.isOn = true
        let vm = make(api)
        let read = Task { await vm.load() }

        #expect(await eventually { vm.snapshot != nil })
        #expect(!vm.hasHistory)
        #expect(vm.trends.isEmpty)

        api.holdHistory.release()
        await read.value
        #expect(vm.hasHistory)
        #expect(vm.trends.count == 5)
    }

    @Test("换到更长的范围：立刻作废旧曲线，按新范围整段重取")
    func switchingToALongerRangeLoadsItFromScratch() async {
        let api = ScriptedMonitorAPI()
        let vm = make(api)
        await vm.load()

        let reload = vm.select(.hour)
        #expect(vm.range == .hour)
        #expect(!vm.hasHistory, "旧范围的曲线马上撤掉，不会把实时的点当成一小时的")
        #expect(vm.trends.isEmpty)
        #expect(vm.snapshot == sampleSnapshot, "此刻的读数不受影响")

        await reload.value
        #expect(api.historyRequests.last == .init(range: .hour, since: nil))
        #expect(vm.labels.count == 360)
        #expect(vm.labels.last == moment(monitorNow - monitorNow % 10, .hour))
    }

    @Test("一天一分钟一个点、一周五分钟一个点")
    func theLongerRangesHaveTheirOwnResolution() async {
        let vm = make(ScriptedMonitorAPI())
        await vm.load()

        await vm.select(.day).value
        #expect(vm.labels.count == 1440)

        await vm.select(.week).value
        #expect(vm.labels.count == 2016)
    }

    @Test("选中已经在看的范围：什么都不发生")
    func selectingTheCurrentRangeDoesNothing() async {
        let api = ScriptedMonitorAPI()
        let vm = make(api)
        await vm.load()

        await vm.select(.live).value

        #expect(api.historyRequests.count == 1)
        #expect(vm.hasHistory)
    }

    @Test("请求在途时换了范围：旧范围的答案丢掉，按新范围再问，只问这两次")
    func anAnswerForARangeNoLongerShownIsThrownAway() async {
        let api = ScriptedMonitorAPI()
        api.holdHistory.isOn = true
        let vm = make(api)
        vm.start()
        #expect(await eventually { api.historyRequests.count == 1 })

        let reload = vm.select(.hour)
        api.holdHistory.releaseFirst()
        #expect(await eventually { api.historyRequests.count == 2 })
        api.holdHistory.isOn = false
        api.holdHistory.release()
        await reload.value

        #expect(api.historyRequests == [.init(range: .live, since: nil), .init(range: .hour, since: nil)])
        #expect(vm.labels.count == 360)
        #expect(vm.range == .hour)
        vm.stop()
    }

    @Test("离开又回到的范围，旧请求的增量不能并进来：它要加到的那份历史已经没了")
    func anIncrementIsNotTakenForARangeThatWasLeftAndComeBackTo() async {
        let clock = ManualClock()
        let api = ScriptedMonitorAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { vm.hasHistory })
        #expect(await clock.waitForSleepers(1))

        // 第二次读发出去的是「比最后一点更新的」，回的是一个 CPU 为 99 的点，它停在半路。
        serveOnePoint(api, cpu: 99)
        api.holdHistory.isOn = true
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.historyRequests.count == 2 })
        #expect(api.historyRequests.last == .init(range: .live, since: monitorNow))

        // 趁它在路上，换到一小时再换回实时；此后的答案是另一份历史。
        api.historyAnswer = { range, _ in
            .success(makeHistory(range, now: monitorNow + 2, count: 3, cpu: { Double(50 + $0) }))
        }
        let toHour = vm.select(.hour)
        let backToLive = vm.select(.live)
        api.holdHistory.isOn = false
        api.holdHistory.release()
        await toHour.value
        await backToLive.value

        #expect(api.historyRequests.last == .init(range: .live, since: nil))
        let total = cpuTotal(vm)
        #expect(Array(total.suffix(3)) == [50, 51, 52])
        #expect(!total.contains(99))
        vm.stop()
    }

    @Test("慢的范围每秒读一次，绝大多数时候没有新点：图不重算；横轴换了一格才重算")
    func aSlowRangeOnlyRebuildsTheChartsWhenSomethingChanged() async {
        let api = ScriptedMonitorAPI()
        let vm = make(api)
        await vm.select(.day).value
        #expect(vm.chartBuilds == 1)

        // 同一分钟里再读一次：服务器的此刻往后走了，但没有新点、也没换格。
        api.historyAnswer = { _, _ in
            .success(History(range: "24h", step: 60, now: monitorNow + 1, points: []))
        }
        await vm.load()
        #expect(vm.history?.now == monitorNow + 1)
        #expect(vm.chartBuilds == 1)

        // 跨过一分钟的界线：横轴往前挪一格，要重算。
        api.historyAnswer = { _, _ in
            .success(History(range: "24h", step: 60, now: monitorNow + 60, points: []))
        }
        await vm.load()
        #expect(vm.chartBuilds == 2)
    }

    // MARK: 轮询

    @Test("每秒读一次：999 毫秒时不读，到 1000 毫秒读，之后一直如此")
    func readsEverySecond() async {
        let clock = ManualClock()
        let api = ScriptedMonitorAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.snapshotCalls == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .milliseconds(999))
        #expect(api.snapshotCalls == 1)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.snapshotCalls == 2 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.snapshotCalls == 3 })
        vm.stop()
    }

    @Test("读数与历史每一轮各读一次")
    func eachRoundReadsBothOnce() async {
        let clock = ManualClock()
        let api = ScriptedMonitorAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { vm.hasHistory })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.historyRequests.count == 2 && api.snapshotCalls == 2 })
        vm.stop()
    }

    @Test("离开页面就不再读")
    func stopsReadingWhenTheViewIsLeft() async {
        let clock = ManualClock()
        let api = ScriptedMonitorAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { vm.hasHistory })
        #expect(await clock.waitForSleepers(1))
        vm.stop()
        await clock.advance(by: .seconds(10))
        #expect(api.snapshotCalls == 1)
    }

    @Test("开始是幂等的：多次出现同一页只有一个轮询")
    func startIsIdempotent() async {
        let clock = ManualClock()
        let api = ScriptedMonitorAPI()
        let vm = make(api, clock: clock)
        vm.start()
        vm.start()
        #expect(await eventually { vm.hasHistory })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.snapshotCalls == 2 })
        vm.stop()
        #expect(api.snapshotCalls == 2)
    }

    @Test("进入后台暂停，回到前台立刻补读一次")
    func pausesInTheBackgroundAndCatchesUpOnReturn() async {
        let clock = ManualClock()
        let api = ScriptedMonitorAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { vm.hasHistory })
        #expect(await clock.waitForSleepers(1))
        vm.pause()
        await clock.advance(by: .seconds(30))
        #expect(api.snapshotCalls == 1)
        vm.resume()
        #expect(await eventually { api.snapshotCalls == 2 })
        vm.stop()
    }

    @Test("下拉刷新并入正在跑的那一次：不会多发请求")
    func refreshJoinsTheRunInFlight() async {
        let clock = ManualClock()
        let api = ScriptedMonitorAPI()
        api.holdSnapshot.isOn = true
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.holdSnapshot.count == 1 })

        let refresh = Task { await vm.refresh() }
        // 让下拉刷新先并进正在跑的那一次，再放行请求。
        for _ in 0..<20 { await Task.yield() }
        api.holdSnapshot.release()
        await refresh.value

        #expect(api.snapshotCalls == 1)
        #expect(api.historyRequests.count == 1)
        vm.stop()
    }

    @Test("视图模型被释放后，轮询的计时器也撤掉（整个页面被换掉时不留下空转的循环）")
    func releasingTheModelEndsThePolling() async {
        let clock = ManualClock()
        let api = ScriptedMonitorAPI()
        weak var released: MonitorViewModel?
        do {
            let vm = make(api, clock: clock)
            released = vm
            vm.start()
            #expect(await eventually { api.snapshotCalls == 1 })
            #expect(await clock.waitForSleepers(1))
        }
        #expect(await eventually { released == nil })
        #expect(await eventually { clock.sleeperCount == 0 })
    }
}
