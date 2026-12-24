import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// 电量一节的读取与轮询，逐条对应 Web 的 `ElectricitySection.test.ts`。
/// 时限是兜底：这里的假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MeterViewModelTests {
    private let zone = TimeZone(identifier: "Asia/Shanghai")!

    private func make(_ api: ScriptedMeterAPI, clock: ManualClock = ManualClock()) -> MeterViewModel {
        MeterViewModel(api: api, clock: clock, timeZone: zone)
    }

    private func moment(_ seconds: Int) -> String {
        MonitorFormat.moment(seconds, range: .day, timeZone: zone)
    }

    /// load 把三条读取各读一遍，相当于页面刚打开时轮询的第一轮。
    private func load(_ vm: MeterViewModel) async {
        await vm.loadStatus()
        await vm.loadUsage()
    }

    /// minuteEnd 是服务器此刻所在那一分钟的起点：横轴的右端。
    private var minuteEnd: Int { monitorNow - monitorNow % 60 }

    private func lastValues(_ vm: MeterViewModel, _ count: Int) -> [Double?] {
        Array(vm.powerSeries.first?.values.suffix(count) ?? [])
    }

    // MARK: 第一次读之前

    @Test("读到之前什么都没有：没有读数、没有曲线、没有柱图，翻月按钮都是禁用的")
    func nothingBeforeTheFirstRead() {
        let vm = make(ScriptedMeterAPI())
        #expect(vm.status == nil)
        #expect(vm.failure == "")
        #expect(!vm.hasPower)
        #expect(vm.labels.isEmpty)
        #expect(vm.powerSeries.isEmpty)
        #expect(vm.by == .day)
        #expect(vm.month == nil)
        #expect(vm.usage == nil)
        #expect(vm.bars == nil)
        #expect(vm.usageFailure == "")
        #expect(vm.shownMonth == "")
        #expect(!vm.canGoToPreviousMonth)
        #expect(!vm.canGoToNextMonth)
    }

    @Test("第一轮：状态读一次，功率读整整十二小时（不带 since），用电量读当月的每天（不指定月份）")
    func theFirstRoundAsksForEverything() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)
        #expect(api.statusCalls == 1)
        #expect(api.powerRequests == [nil])
        #expect(api.usageRequests == [.init(by: .day, month: nil)])
        #expect(vm.status == makeMeterStatus())
        #expect(vm.hasPower)
        #expect(vm.failure == "")
        #expect(vm.usageFailure == "")
    }

    // MARK: 功率曲线

    @Test("十二小时按每分钟一格铺满 720 格，右端是服务器此刻所在的那一分钟")
    func twelveHoursAtAMinuteASlot() async {
        let vm = make(ScriptedMeterAPI())
        await load(vm)
        #expect(vm.labels.count == 720)
        #expect(vm.labels.last == moment(minuteEnd))
        #expect(vm.labels.dropLast().last == moment(minuteEnd - 60))
    }

    @Test("上报了的那一分钟画上点，别处都是空洞；曲线叫「功率」，轴自己找")
    func reportedMinutesAreDrawnAndTheRestAreHoles() async {
        let vm = make(ScriptedMeterAPI())
        await load(vm)
        #expect(vm.powerSeries.first?.label == "功率")
        #expect(lastValues(vm, 4) == [nil, 40, 41, 42])
        #expect(vm.powerSeries.first?.values.prefix(716).allSatisfy { $0 == nil } == true)
        // 峰值 42：整齐的间隔里最小的、让四格装得下的是 20，轴顶 60。
        #expect(vm.powerAxis.max == 60)
        #expect(vm.powerAxis.step == 20)
    }

    @Test("再读时只要从最后一分钟起的点，那一分钟用更新的平均值替换")
    func theLastMinuteIsReplacedByItsNewerAverage() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)

        api.powerAnswer = { _ in .success(makePowerHistory(now: monitorNow + 5, count: 1, watts: { _ in 43 })) }
        await vm.loadStatus()

        #expect(api.powerRequests == [nil, minuteEnd])
        #expect(lastValues(vm, 4) == [nil, 40, 41, 43])
    }

    @Test("新的一分钟开始时，横轴跟着服务器的钟往右滑一格")
    func slidesWithTheServersClock() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)

        api.powerAnswer = { _ in .success(makePowerHistory(now: monitorNow + 60, count: 1, watts: { _ in 44 })) }
        await vm.loadStatus()

        #expect(vm.labels.last == moment(minuteEnd + 60))
        #expect(lastValues(vm, 5) == [nil, 40, 41, 42, 44])
    }

    @Test("滑出十二小时的分钟被丢掉：原来的三个点都不在了")
    func minutesThatSlidOutAreLetGo() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)

        api.powerAnswer = { _ in .success(makePowerHistory(now: monitorNow + 12 * 3600, count: 1, watts: { _ in 7 })) }
        await vm.loadStatus()

        #expect(vm.powerSeries.first?.values.compactMap { $0 } == [7])
        // 不光是画不出来：窗口外的点也不再留在内存里，页面开着几天也不会越积越多。
        #expect(vm.loadedPoints.map(\.w) == [7])
    }

    @Test("服务器的钟在同一分钟里走了几秒：横轴没换格，图不重算；越过分钟的边界才重算")
    func aClockThatMovedWithinTheSameMinuteDoesNotRebuild() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)
        #expect(vm.chartBuilds == 1)

        api.powerAnswer = { _ in .success(makePowerHistory(now: monitorNow + 15, count: 3, watts: { 40 + Double($0) }))
        }
        await vm.loadStatus()
        #expect(vm.chartBuilds == 1)

        api.powerAnswer = { _ in .success(makePowerHistory(now: monitorNow + 45, count: 3, watts: { 40 + Double($0) }))
        }
        await vm.loadStatus()
        #expect(vm.chartBuilds == 2)
    }

    @Test("什么都没变的一轮不重算图：每 5 秒读一次，绝大多数时候这一分钟的点没变")
    func unchangedRoundsDoNotRebuildTheChart() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)
        #expect(vm.chartBuilds == 1)

        // 增量只带最后一分钟、内容与已有的一样。
        api.powerAnswer = { _ in .success(makePowerHistory(count: 1, watts: { _ in 42 })) }
        await vm.loadStatus()
        await vm.loadStatus()
        #expect(vm.chartBuilds == 1)

        api.powerAnswer = { _ in .success(makePowerHistory(count: 1, watts: { _ in 45 })) }
        await vm.loadStatus()
        #expect(vm.chartBuilds == 2)
    }

    @Test("峰值是十二小时里最高的那一分钟；一个点都没有时没有峰值，全是空值算空曲线")
    func powerPeakAndEmpty() async {
        let api = ScriptedMeterAPI()
        api.powerAnswer = { _ in .success(makePowerHistory(count: 0)) }
        let empty = make(api)
        await empty.loadStatus()
        #expect(empty.powerPeak == nil)
        #expect(empty.powerIsEmpty)

        let peakAPI = ScriptedMeterAPI()
        let vm = make(peakAPI)
        #expect(vm.powerPeak == nil)
        #expect(!vm.powerIsEmpty)
        await vm.loadStatus()
        #expect(vm.powerPeak == 42)
        #expect(!vm.powerIsEmpty)
    }

    // MARK: 读数

    @Test("新的读数到了就换上：功率与今日用电量")
    func newFiguresReplaceTheOldOnes() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)

        api.statusAnswer = .success(
            makeMeterStatus(
                reading: MeterReading(power: 61.5, voltage: 225, current: 0.3, energy: 1, age: 1), todayKWh: 0.6))
        await vm.loadStatus()

        #expect(vm.status?.reading?.power == 61.5)
        #expect(vm.status?.todayKWh == 0.6)
    }

    // MARK: 用电量

    @Test("当月每天一根柱子，今天用实色；合计是柱子的和")
    func aBarForEachDayOfTheMonth() async {
        let vm = make(ScriptedMeterAPI())
        await load(vm)
        let bars = vm.bars
        #expect(bars?.labels.count == 30)
        #expect(bars?.highlight == 26)
        #expect(bars?.total == 0.912)
        #expect(vm.shownMonth == "2026-11")
    }

    @Test("换到按月：覆盖整个保留窗口的 12 个月，今年当月用实色，不再有翻月按钮可用")
    func switchingToTheMonths() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)

        await vm.selectBy(.month).value
        #expect(api.usageRequests.last == .init(by: .month, month: nil))
        #expect(vm.by == .month)
        #expect(vm.bars?.labels.count == 12)
        #expect(Array(vm.bars?.data.suffix(2) ?? []) == [20, 12.345])
        #expect(vm.bars?.highlight == 11)
        #expect(vm.bars?.total == 32.345)
    }

    @Test("翻到上一个月：按名字去要，并写明是哪个月")
    func stepsBackAMonth() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)

        await vm.stepMonth(-1).value
        #expect(api.usageRequests.last == .init(by: .day, month: "2026-10"))
        #expect(vm.shownMonth == "2026-10")
        #expect(vm.bars?.labels.count == 31)
        #expect(vm.bars?.highlight == nil)
    }

    @Test("翻回当月：把选择还给服务器，之后跨了月也会自己跟着走")
    func stepsForwardToTheCurrentMonthByLeavingTheChoiceToTheServer() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)
        await vm.stepMonth(-1).value

        await vm.stepMonth(1).value
        #expect(api.usageRequests.last == .init(by: .day, month: nil))
        #expect(vm.month == nil)
        #expect(vm.bars?.highlight == 26)
    }

    @Test("到了服务器允许的窗口两头就不能再翻")
    func stopsAtBothEndsOfTheWindow() async {
        let api = ScriptedMeterAPI()
        api.usageAnswer = { by, month in
            .success(makeUsage(by: by.rawValue, month: month ?? "2026-11", from: "2026-10", to: "2026-11"))
        }
        let vm = make(api)
        await load(vm)
        #expect(!vm.canGoToNextMonth)
        #expect(vm.canGoToPreviousMonth)

        await vm.stepMonth(-1).value
        #expect(!vm.canGoToPreviousMonth)
        #expect(vm.canGoToNextMonth)

        // 到头之后再翻什么也不发生。
        let before = api.usageRequests.count
        await vm.stepMonth(-1).value
        #expect(api.usageRequests.count == before)
        #expect(vm.shownMonth == "2026-10")
    }

    @Test("从按月回到按日时记得原来看的那个月")
    func remembersTheMonthAcrossTheMonthsView() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)
        await vm.stepMonth(-1).value
        await vm.selectBy(.month).value

        await vm.selectBy(.day).value
        #expect(api.usageRequests.last == .init(by: .day, month: "2026-10"))
    }

    @Test("选的还是当前的口径、月份翻不动时什么也不做")
    func choosingWhatIsAlreadyChosenDoesNothing() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)
        let before = api.usageRequests.count

        await vm.selectBy(.day).value
        await vm.stepMonth(1).value
        #expect(api.usageRequests.count == before)
    }

    @Test("换月的那一刻旧柱图立刻作废，写明新月份「正在加载…」，而不是把旧月份的柱子画在新月份的名下；翻月按钮不闪成禁用")
    func theOldMonthIsNotDrawnUnderTheNameOfTheNewOne() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)
        api.holdUsage.isOn = true

        let step = vm.stepMonth(-1)
        #expect(vm.usage == nil)
        #expect(vm.bars == nil)
        #expect(vm.shownMonth == "2026-10")
        #expect(vm.canGoToNextMonth)
        #expect(vm.canGoToPreviousMonth)

        #expect(await eventually { api.holdUsage.count == 1 })
        api.holdUsage.isOn = false
        api.holdUsage.release()
        await step.value
        #expect(vm.bars?.labels.count == 31)
    }

    @Test("请求在路上时换了口径，旧口径的答案不能显示成现在这个口径的，并且按新口径再要一次")
    func aStaleAnswerForAChoiceNoLongerShownIsDiscarded() async {
        let api = ScriptedMeterAPI()
        api.holdUsage.isOn = true
        let vm = make(api)
        let first = Task { await vm.loadUsage() }
        #expect(await eventually { api.holdUsage.count == 1 })

        // 按日的答案停在路上；换到按月，按月的请求也发出去了。
        let reload = vm.selectBy(.month)
        #expect(await eventually { api.holdUsage.count == 2 })
        api.holdUsage.isOn = false
        api.holdUsage.release()
        await first.value
        await reload.value

        #expect(api.usageRequests.first == .init(by: .day, month: nil))
        #expect(api.usageRequests.last == .init(by: .month, month: nil))
        #expect(vm.by == .month)
        #expect(vm.bars?.labels.count == 12)
    }

    @Test("迟到的旧答案先回来也不能显示：丢掉后马上按新口径再要一次，页面仍在「正在加载…」")
    func aStaleAnswerIsDroppedBeforeTheNewOneArrives() async {
        let api = ScriptedMeterAPI()
        api.holdUsage.isOn = true
        let vm = make(api)
        let first = Task { await vm.loadUsage() }
        #expect(await eventually { api.holdUsage.count == 1 })
        let reload = vm.selectBy(.month)
        #expect(await eventually { api.holdUsage.count == 2 })

        // 只放走按日的答案：它属于已经换掉的口径，第三个请求就是丢掉它之后的重来。
        api.holdUsage.releaseFirst()
        #expect(await eventually { api.usageRequests.count == 3 })
        #expect(vm.usage == nil)
        #expect(vm.bars == nil)
        #expect(vm.usageFailure == "")

        api.holdUsage.isOn = false
        api.holdUsage.release()
        await first.value
        await reload.value
        #expect(vm.bars?.labels.count == 12)
    }

    @Test("迟到的旧失败也不能显示：换了口径之后，旧口径的失败与现在无关")
    func aStaleFailureIsNotShown() async {
        let api = ScriptedMeterAPI()
        api.usageAnswer = { by, _ in by == .day ? .failure(networkDown) : .success(sampleMonths) }
        api.holdUsage.isOn = true
        let vm = make(api)
        let first = Task { await vm.loadUsage() }
        #expect(await eventually { api.holdUsage.count == 1 })
        let reload = vm.selectBy(.month)
        #expect(await eventually { api.holdUsage.count == 2 })

        api.holdUsage.releaseFirst()
        #expect(await eventually { api.usageRequests.count == 3 })
        #expect(vm.usageFailure == "")

        api.holdUsage.isOn = false
        api.holdUsage.release()
        await first.value
        await reload.value
        #expect(vm.usageFailure == "")
        #expect(vm.bars?.labels.count == 12)
    }

    @Test("按月看整个窗口，不带月份：之前翻到的那个月只留给回到按日时用")
    func theMonthsViewNeverCarriesAMonth() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)
        await vm.stepMonth(-1).value
        #expect(api.usageRequests.last == .init(by: .day, month: "2026-10"))

        await vm.selectBy(.month).value
        #expect(api.usageRequests.last == .init(by: .month, month: nil))
    }

    @Test("停下时还在路上的读取，回来之后也不再落到页面上：状态、功率曲线与用电量三条都是")
    func answersThatArriveAfterStoppingAreNotShown() async {
        let api = ScriptedMeterAPI()
        api.holdStatus.isOn = true
        api.holdPower.isOn = true
        api.holdUsage.isOn = true
        let vm = make(api)
        vm.start()
        #expect(
            await eventually {
                api.holdStatus.count == 1 && api.holdPower.count == 1 && api.holdUsage.count == 1
            })

        vm.stop()
        api.holdStatus.isOn = false
        api.holdPower.isOn = false
        api.holdUsage.isOn = false
        api.holdStatus.release()
        api.holdPower.release()
        api.holdUsage.release()
        #expect(await !eventually(timeout: .milliseconds(100)) { vm.status != nil || vm.hasPower || vm.usage != nil })
    }

    @Test("开始是幂等的：多次出现同一页只有一份轮询，不会再多读一遍")
    func startingTwiceStillPollsOnce() async {
        let clock = ManualClock()
        let api = ScriptedMeterAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { vm.hasPower && vm.bars != nil })
        #expect(await clock.waitForSleepers(2))

        vm.start()
        // 若第二次又开了一份轮询，它会立刻再读一遍；这里等一小会儿，确认没有。
        #expect(await !eventually(timeout: .milliseconds(100)) { api.statusCalls > 1 || api.usageRequests.count > 1 })
        vm.stop()
    }

    @Test("一个月一条记录也没有时：柱图没有数据可画，合计是 0")
    func aMonthWithNoRecord() async {
        let api = ScriptedMeterAPI()
        api.usageAnswer = { _, _ in .success(makeUsage(rows: [])) }
        let vm = make(api)
        await load(vm)
        #expect(vm.bars?.hasData == false)
        #expect(vm.bars?.total == 0)
    }

    // MARK: 轮询

    @Test("状态与功率每 5 秒读一次，用电量每半分钟读一次")
    func pollsStatusEveryFiveSecondsAndUsageEveryHalfMinute() async {
        let clock = ManualClock()
        let api = ScriptedMeterAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.statusCalls == 1 && api.usageRequests.count == 1 })
        #expect(await clock.waitForSleepers(2))

        await clock.advance(by: .milliseconds(4_999))
        #expect(api.statusCalls == 1)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.statusCalls == 2 && api.powerRequests.count == 2 })
        #expect(api.usageRequests.count == 1)

        // 再往后走到第 30 秒：状态一共读了七次（第 0、5、10、15、20、25、30 秒），用电量第二次。
        for expected in 3...7 {
            #expect(await clock.waitForSleepers(2))
            await clock.advance(by: .seconds(5))
            #expect(await eventually { api.statusCalls == expected })
        }
        #expect(await eventually { api.usageRequests.count == 2 })
        vm.stop()
    }

    @Test("停下之后不再读")
    func stoppingEndsThePolling() async {
        let clock = ManualClock()
        let api = ScriptedMeterAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { vm.hasPower && vm.bars != nil })
        #expect(await clock.waitForSleepers(2))

        vm.stop()
        await clock.advance(by: .seconds(120))
        #expect(api.statusCalls == 1)
        #expect(api.usageRequests.count == 1)
    }

    @Test("后台暂停、回到前台立刻各补读一次")
    func pausingAndResuming() async {
        let clock = ManualClock()
        let api = ScriptedMeterAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { vm.hasPower && vm.bars != nil })
        #expect(await clock.waitForSleepers(2))

        vm.pause()
        await clock.advance(by: .seconds(120))
        #expect(api.statusCalls == 1)
        #expect(api.usageRequests.count == 1)

        vm.resume()
        #expect(await eventually { api.statusCalls == 2 && api.usageRequests.count == 2 })
        vm.stop()
    }

    @Test("视图模型被释放后，两条轮询的计时器也撤掉（一节被折叠时不留下空转的循环）")
    func releasingTheModelEndsThePolling() async {
        let clock = ManualClock()
        let api = ScriptedMeterAPI()
        weak var released: MeterViewModel?
        do {
            let vm = make(api, clock: clock)
            released = vm
            vm.start()
            #expect(await eventually { api.statusCalls == 1 })
            #expect(await clock.waitForSleepers(2))
        }
        #expect(await eventually { released == nil })
        #expect(await eventually { clock.sleeperCount == 0 })
    }

    // MARK: 读失败

    @Test("三条都失败：写下服务器的原话，没有读数；之后读到了就清掉失败")
    func everythingFailsThenRecovers() async {
        let api = ScriptedMeterAPI()
        api.statusAnswer = .failure(networkDown)
        api.powerAnswer = { _ in .failure(networkDown) }
        api.usageAnswer = { _, _ in .failure(networkDown) }
        let vm = make(api)
        await load(vm)
        #expect(vm.failure == "网络连接失败，请检查网络后重试")
        #expect(vm.usageFailure == "网络连接失败，请检查网络后重试")
        #expect(vm.status == nil)
        #expect(!vm.hasPower)
        #expect(vm.bars == nil)

        api.statusAnswer = .success(makeMeterStatus())
        api.powerAnswer = { _ in .success(makePowerHistory(count: 3, watts: { 40 + Double($0) })) }
        api.usageAnswer = { by, month in .success(by == .month ? sampleMonths : sampleDays(of: month)) }
        await load(vm)
        #expect(vm.failure == "")
        #expect(vm.usageFailure == "")
        #expect(vm.status?.reading?.power == 48.2)
        #expect(vm.bars != nil)
    }

    @Test("之后某次读失败：留着上一次的读数与曲线并记下原因")
    func laterFailureKeepsWhatItHas() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)

        let down = ApiError(status: 502, message: "服务暂时不可用（HTTP 502）")
        api.statusAnswer = .failure(down)
        api.powerAnswer = { _ in .failure(down) }
        await vm.loadStatus()

        #expect(vm.failure == "服务暂时不可用（HTTP 502）")
        #expect(vm.status?.reading?.power == 48.2)
        #expect(vm.hasPower)
        #expect(lastValues(vm, 3) == [40, 41, 42])
    }

    @Test("只有功率历史读不到：读数照常显示，失败原因是它的")
    func onlyThePowerHistoryFails() async {
        let api = ScriptedMeterAPI()
        api.powerAnswer = { _ in .failure(networkDown) }
        let vm = make(api)
        await load(vm)
        #expect(vm.status?.reading?.power == 48.2)
        #expect(!vm.hasPower)
        #expect(vm.failure == "网络连接失败，请检查网络后重试")
    }

    @Test("两个都失败时写第一个的原因：按状态、功率的顺序，不看谁先回来")
    func theFirstFailureByOrderIsTheOneShown() async {
        let api = ScriptedMeterAPI()
        api.statusAnswer = .failure(ApiError(status: 502, message: "状态的失败"))
        api.powerAnswer = { _ in .failure(ApiError(status: 0, message: "功率的失败")) }
        // 状态停在半路：功率先失败回来，状态后失败回来。
        api.holdStatus.isOn = true
        let vm = make(api)
        let read = Task { await vm.loadStatus() }
        #expect(await eventually { api.holdStatus.count == 1 && api.powerRequests.count == 1 })

        api.holdStatus.release()
        await read.value

        #expect(vm.failure == "状态的失败")
    }

    @Test("用电量读不到：原因写在用电量旁边，不算整节的失败，读数照常显示")
    func usageFailureIsItsOwn() async {
        let api = ScriptedMeterAPI()
        api.usageAnswer = { _, _ in .failure(networkDown) }
        let vm = make(api)
        await load(vm)
        #expect(vm.usageFailure == "网络连接失败，请检查网络后重试")
        #expect(vm.failure == "")
        #expect(vm.status?.reading?.power == 48.2)
        #expect(vm.bars == nil)
    }

    @Test("不是服务器的失败用兜底文案，不把内部的话讲给用户")
    func anUnexpectedFailureHasWordsOfItsOwn() async {
        let api = ScriptedMeterAPI()
        api.unexpectedFailure = true
        let vm = make(api)
        await load(vm)
        #expect(vm.failure == Messages.fallbackFailure)
        #expect(vm.usageFailure == Messages.fallbackFailure)
        #expect(!vm.failure.contains("x is not a function"))
    }

    @Test("读取被取消（离开页面时）不是失败，也不动现有的内容")
    func cancellationIsNotAFailure() async {
        let api = ScriptedMeterAPI()
        let vm = make(api)
        await load(vm)

        api.throwsCancellation = true
        await load(vm)
        #expect(vm.failure == "")
        #expect(vm.usageFailure == "")
        #expect(vm.status != nil)
        #expect(vm.bars != nil)
    }
}
