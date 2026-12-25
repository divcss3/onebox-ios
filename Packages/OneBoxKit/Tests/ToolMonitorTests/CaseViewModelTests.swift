import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// 机箱温度一节的读取、换范围与轮询，逐条对应 Web 的 `CaseSection.test.ts`。
/// 时限是兜底：这里的假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct CaseViewModelTests {
    private let zone = TimeZone(identifier: "Asia/Shanghai")!

    private func make(_ api: ScriptedCaseAPI, clock: ManualClock = ManualClock()) -> CaseViewModel {
        CaseViewModel(api: api, clock: clock, timeZone: zone)
    }

    private func moment(_ seconds: Int, _ range: HistoryRange) -> String {
        MonitorFormat.moment(seconds, range: range, timeZone: zone)
    }

    private var endOfDay: Int { monitorNow - monitorNow % 300 }
    private var endOfThreeDays: Int { monitorNow - monitorNow % 900 }

    // MARK: 第一次读之前与读失败

    @Test("读到之前什么都没有：没有曲线、没有说明、没有失败；图例里已经有「机箱」两个字，数是破折号")
    func nothingBeforeTheFirstRead() {
        let vm = make(ScriptedCaseAPI())
        #expect(!vm.hasHistory)
        #expect(vm.failure == "")
        #expect(vm.note == nil)
        #expect(vm.reading == "")
        #expect(vm.labels.isEmpty)
        #expect(vm.range == .day)
        #expect(vm.temperature.map(\.label) == ["温度"])
        #expect(vm.temperature.first?.values.isEmpty == true)
        #expect(vm.humidity.map(\.label) == ["湿度"])
        #expect(vm.humidity.first?.axis == .right)
    }

    @Test("第一次读先要最近 24 小时")
    func asksForADayFirst() async {
        let api = ScriptedCaseAPI()
        let vm = make(api)
        await vm.load()
        #expect(api.requests == [.day])
        #expect(vm.hasHistory)
        #expect(vm.failure == "")
    }

    @Test("第一次就失败：写下服务器的原话，什么都没有；重试读到后清掉失败")
    func firstReadFailureThenRetry() async {
        let api = ScriptedCaseAPI()
        api.answer = { _ in .failure(networkDown) }
        let vm = make(api)
        await vm.load()
        #expect(vm.failure == "网络连接失败，请检查网络后重试")
        #expect(!vm.hasHistory)

        api.answer = { .success(makeCaseHistory(range: $0)) }
        await vm.refresh()
        #expect(vm.failure == "")
        #expect(vm.hasHistory)
    }

    @Test("之后某次读失败：留着上一次的曲线并记下原因，读到了就恢复")
    func laterFailureKeepsTheCurveThenRecovers() async {
        let api = ScriptedCaseAPI()
        let vm = make(api)
        await vm.load()
        let before = vm.temperature

        api.answer = { _ in .failure(networkDown) }
        await vm.load()
        #expect(vm.failure == "网络连接失败，请检查网络后重试")
        #expect(vm.hasHistory)
        #expect(vm.temperature.first?.values == before.first?.values)

        api.answer = { .success(makeCaseHistory(range: $0)) }
        await vm.load()
        #expect(vm.failure == "")
    }

    @Test("读取被取消（离开页面时）不是失败，也不动现有的曲线")
    func cancellationIsNotAFailure() async {
        let api = ScriptedCaseAPI()
        let vm = make(api)
        await vm.load()

        api.throwsCancellation = true
        await vm.load()
        #expect(vm.failure == "")
        #expect(vm.hasHistory)
    }

    // MARK: 曲线

    @Test("一天按 5 分钟一格铺满 288 格，右端是服务器此刻所在的那一格")
    func aDayAtFiveMinutesASlot() async {
        let vm = make(ScriptedCaseAPI())
        await vm.load()
        #expect(vm.labels.count == 288)
        #expect(vm.labels.last == moment(endOfDay, .day))
        #expect(vm.labels.dropLast().last == moment(endOfDay - 300, .day))
    }

    @Test("量到的读数画在量到的那一格，别处都是空洞")
    func readingsLandInTheirOwnSlots() async {
        let vm = make(ScriptedCaseAPI())
        await vm.load()
        let heat = vm.temperature.first
        #expect(heat?.label == "温度")
        #expect(Array(heat?.values.suffix(4) ?? []) == [nil, 30, 31, 31.4])
        #expect(heat?.values.prefix(284).allSatisfy { $0 == nil } == true)
        #expect(Array(vm.humidity.first?.values.suffix(4) ?? []) == [nil, 40, 42.6, 45.2])
    }

    @Test("湿度的纵轴固定到 100，与别的百分比一样；温度的轴自己找")
    func axes() async {
        let vm = make(ScriptedCaseAPI())
        await vm.load()
        #expect(vm.humidityAxis.max == 100)
        // 峰值 31.4：整齐的间隔里最小的、让四格装得下的是 10，轴顶 40。
        #expect(vm.temperatureAxis.max == 40)
        #expect(vm.temperatureAxis.step == 10)
    }

    @Test("服务器一个点都没有时曲线全是空的：图上写「暂无数据」")
    func noPointsAtAll() async {
        let api = ScriptedCaseAPI()
        api.answer = {
            .success(
                makeCaseHistory(
                    range: $0, sensor: CaseSensor(state: "absent", message: "没有找到 CP2112"), reading: nil,
                    points: []))
        }
        let vm = make(api)
        await vm.load()
        #expect(vm.hasHistory)
        #expect(TrendLegend.isEmpty(vm.temperature))
        #expect(TrendLegend.isEmpty(vm.humidity))
        #expect(vm.labels.count == 288)
    }

    // MARK: 说明与读数

    @Test("此刻的读数：温度、湿度，以及多久之前读到的")
    func readingText() async {
        let vm = make(ScriptedCaseAPI())
        await vm.load()
        #expect(vm.reading == "31.4 °C · 湿度 45.2% · 刚刚")
    }

    @Test("传感器正常时没有说明：数字本身就是答案")
    func noNoteWhileWorking() async {
        let vm = make(ScriptedCaseAPI())
        await vm.load()
        #expect(vm.note == nil)
    }

    @Test("没插传感器：用服务器自己的话平静地说，没有读数可写")
    func absentSensor() async {
        let api = ScriptedCaseAPI()
        let message = "没有找到 CP2112：USB 还没插上，或系统没有加载 hid-cp2112 驱动"
        api.answer = {
            .success(
                makeCaseHistory(
                    range: $0, sensor: CaseSensor(state: "absent", message: message), reading: nil, points: []))
        }
        let vm = make(api)
        await vm.load()
        #expect(vm.note == StatusNote(tone: .idle, text: message))
        #expect(vm.reading == "")
    }

    @Test("传感器暂时读不到、摘要里还留着最后读数：降成警告")
    func sensorStoppedAnswering() async {
        let api = ScriptedCaseAPI()
        api.answer = {
            .success(
                makeCaseHistory(
                    range: $0, sensor: CaseSensor(state: "error", message: "读取超时：传感器没有及时回答"),
                    reading: CaseReading(temperature: 31.4, humidity: 45.2, age: 125)))
        }
        let vm = make(api)
        await vm.load()
        #expect(vm.note == StatusNote(tone: .warn, text: "读取超时：传感器没有及时回答"))
        #expect(vm.reading == "31.4 °C · 湿度 45.2% · 2 分钟 5 秒前")
    }

    @Test("服务器说一切正常、读数却整整一分钟没更新：警告")
    func staleReadings() async {
        let api = ScriptedCaseAPI()
        api.answer = {
            .success(makeCaseHistory(range: $0, reading: CaseReading(temperature: 31.4, humidity: 45.2, age: 60)))
        }
        let vm = make(api)
        await vm.load()
        #expect(vm.note?.tone == .warn)
    }

    @Test("传感器恢复后说明消失")
    func theNoteGoesAway() async {
        let api = ScriptedCaseAPI()
        api.answer = {
            .success(makeCaseHistory(range: $0, sensor: CaseSensor(state: "error", message: "读取超时"), reading: nil))
        }
        let vm = make(api)
        await vm.load()
        #expect(vm.note?.tone == .error)

        api.answer = { .success(makeCaseHistory(range: $0)) }
        await vm.load()
        #expect(vm.note == nil)
    }

    // MARK: 换范围

    @Test("换到 3 天：马上按 3 天重读，一格 15 分钟、仍是 288 格，横轴的时刻带日期")
    func choosingThreeDays() async {
        let api = ScriptedCaseAPI()
        let vm = make(api)
        await vm.load()

        await vm.select(.threeDays).value
        #expect(api.requests == [.day, .threeDays])
        #expect(vm.range == .threeDays)
        #expect(vm.labels.count == 288)
        #expect(vm.labels.last == moment(endOfThreeDays, .week))
        #expect(vm.labels.last?.contains("-") == true)
    }

    @Test("换范围的那一刻旧曲线立刻作废，但摘要与传感器状态留着：图写「正在加载…」，摘要不闪成占位")
    func theOtherRangeLoadsFromScratch() async {
        let api = ScriptedCaseAPI()
        let vm = make(api)
        await vm.load()
        api.hold.isOn = true

        let reload = vm.select(.threeDays)
        #expect(!vm.hasHistory)
        #expect(vm.labels.isEmpty)
        #expect(vm.latestReading != nil)
        #expect(vm.reading == "31.4 °C · 湿度 45.2% · 刚刚")
        #expect(vm.temperature.first?.values.isEmpty == true)

        #expect(await eventually { api.hold.count == 1 })
        api.hold.isOn = false
        api.hold.release()
        await reload.value
        #expect(vm.hasHistory)
    }

    @Test("换范围时传感器的说明不消失：等新回答回来再换")
    func keepsTheSensorNoteAcrossARangeSwitch() async {
        let api = ScriptedCaseAPI()
        api.answer = {
            .success(
                makeCaseHistory(
                    range: $0, sensor: CaseSensor(state: "error", message: "读取超时：传感器没有及时回答"),
                    reading: CaseReading(temperature: 31.4, humidity: 45.2, age: 125)))
        }
        let vm = make(api)
        await vm.load()
        #expect(vm.note == StatusNote(tone: .warn, text: "读取超时：传感器没有及时回答"))
        api.hold.isOn = true

        let reload = vm.select(.threeDays)
        #expect(vm.note == StatusNote(tone: .warn, text: "读取超时：传感器没有及时回答"))
        #expect(vm.reading == "31.4 °C · 湿度 45.2% · 2 分钟 5 秒前")

        #expect(await eventually { api.hold.count == 1 })
        api.hold.isOn = false
        api.hold.release()
        await reload.value
        #expect(vm.note == StatusNote(tone: .warn, text: "读取超时：传感器没有及时回答"))
    }

    @Test("选的还是当前这个范围就什么也不做")
    func choosingTheSameRangeDoesNothing() async {
        let api = ScriptedCaseAPI()
        let vm = make(api)
        await vm.load()
        await vm.select(.day).value
        #expect(api.requests == [.day])
    }

    @Test("请求在路上时换了范围，旧范围的答案不能显示成现在这个范围的")
    func aStaleAnswerForAChosenAwayRangeIsIgnored() async {
        let api = ScriptedCaseAPI()
        api.hold.isOn = true
        let vm = make(api)
        let first = Task { await vm.load() }
        #expect(await eventually { api.hold.count == 1 })

        // 24 小时的答案停在路上；换到 3 天后，3 天的答案先回来。
        let reload = vm.select(.threeDays)
        #expect(await eventually { api.hold.count == 2 })
        api.hold.isOn = false
        api.hold.release()
        await first.value
        await reload.value

        #expect(vm.range == .threeDays)
        #expect(vm.labels.last == moment(endOfThreeDays, .week))
        // 24 小时的答案被丢掉后，按 3 天重读了：最后一次请求一定是 3 天。
        #expect(api.requests.last == .threeDays)
        #expect(vm.hasHistory)
    }

    @Test("迟到的旧答案先回来也不能显示：丢掉后马上按新范围再要一次，页面仍在「正在加载…」")
    func aStaleAnswerIsDroppedBeforeTheNewOneArrives() async {
        let api = ScriptedCaseAPI()
        api.hold.isOn = true
        let vm = make(api)
        let first = Task { await vm.load() }
        #expect(await eventually { api.hold.count == 1 })
        let reload = vm.select(.threeDays)
        #expect(await eventually { api.hold.count == 2 })

        // 只放走 24 小时的答案：它属于已经换掉的范围，第三个请求就是丢掉它之后的重来。
        api.hold.releaseFirst()
        #expect(await eventually { api.requests.count == 3 })
        #expect(!vm.hasHistory)
        #expect(vm.labels.isEmpty)
        #expect(vm.reading == "")
        #expect(vm.latestReading == nil)
        #expect(vm.failure == "")

        api.hold.isOn = false
        api.hold.release()
        await first.value
        await reload.value
        #expect(vm.hasHistory)
        #expect(vm.labels.last == moment(endOfThreeDays, .week))
    }

    @Test("迟到的旧失败也不能显示：换了范围之后，旧范围的失败与现在无关")
    func aStaleFailureIsNotShown() async {
        let api = ScriptedCaseAPI()
        api.answer = { $0 == .day ? .failure(networkDown) : .success(makeCaseHistory(range: $0)) }
        api.hold.isOn = true
        let vm = make(api)
        let first = Task { await vm.load() }
        #expect(await eventually { api.hold.count == 1 })
        let reload = vm.select(.threeDays)
        #expect(await eventually { api.hold.count == 2 })

        api.hold.releaseFirst()
        #expect(await eventually { api.requests.count == 3 })
        #expect(vm.failure == "")

        api.hold.isOn = false
        api.hold.release()
        await first.value
        await reload.value
        #expect(vm.failure == "")
        #expect(vm.hasHistory)
    }

    // MARK: 画图的输入

    @Test("服务器的钟在同一格里走了几秒：横轴没换格，图不重算；越过格子的边界才重算")
    func aClockThatMovedWithinTheSameSlotDoesNotRebuild() async {
        let api = ScriptedCaseAPI()
        let vm = make(api)
        await vm.load()
        #expect(vm.chartBuilds == 1)

        api.answer = { .success(makeCaseHistory(range: $0, now: monitorNow + 15)) }
        await vm.load()
        #expect(vm.chartBuilds == 1)

        api.answer = { .success(makeCaseHistory(range: $0, now: monitorNow + 150)) }
        await vm.load()
        #expect(vm.chartBuilds == 2)
    }

    @Test("什么都没变的一轮不重算图：每 15 秒读一次，绝大多数时候横轴与点都没变")
    func unchangedRoundsDoNotRebuildTheCharts() async {
        let vm = make(ScriptedCaseAPI())
        await vm.load()
        #expect(vm.chartBuilds == 1)
        await vm.load()
        await vm.load()
        #expect(vm.chartBuilds == 1)
    }

    @Test("多了一个点、或右端换了一格，就重算")
    func aNewPointOrANewSlotRebuilds() async {
        let api = ScriptedCaseAPI()
        let vm = make(api)
        await vm.load()

        api.answer = {
            .success(
                makeCaseHistory(
                    range: $0, points: [CasePoint(t: monitorNow - monitorNow % 300, temp: 33, rh: 50)]))
        }
        await vm.load()
        #expect(vm.chartBuilds == 2)

        // 五分钟过去，右端换了一格。
        api.answer = {
            .success(
                makeCaseHistory(
                    range: $0, now: monitorNow + 300,
                    points: [CasePoint(t: monitorNow - monitorNow % 300, temp: 33, rh: 50)]))
        }
        await vm.load()
        #expect(vm.chartBuilds == 3)
    }

    @Test("说明与读数每轮都重写：读数越来越旧要让人看得出来")
    func theReadingAgesAcrossRounds() async {
        let api = ScriptedCaseAPI()
        let vm = make(api)
        await vm.load()
        #expect(vm.reading.hasSuffix("刚刚"))

        api.answer = {
            .success(makeCaseHistory(range: $0, reading: CaseReading(temperature: 31.4, humidity: 45.2, age: 20)))
        }
        await vm.load()
        #expect(vm.reading == "31.4 °C · 湿度 45.2% · 20 秒前")
        // 图没有重算：点与横轴都没变。
        #expect(vm.chartBuilds == 1)
    }

    // MARK: 轮询

    @Test("每 15 秒读一次，读的是正在看的那个范围：14.999 秒时不读，到 15 秒读")
    func readsEveryFifteenSeconds() async {
        let clock = ManualClock()
        let api = ScriptedCaseAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.requests.count == 1 })
        #expect(await clock.waitForSleepers(1))

        await vm.select(.threeDays).value
        #expect(api.requests == [.day, .threeDays])
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .milliseconds(14_999))
        #expect(api.requests.count == 2)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.requests.count == 3 })
        #expect(api.requests.last == .threeDays)
        vm.stop()
    }

    @Test("停下之后不再读")
    func stoppingEndsThePolling() async {
        let clock = ManualClock()
        let api = ScriptedCaseAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { vm.hasHistory })
        #expect(await clock.waitForSleepers(1))

        vm.stop()
        await clock.advance(by: .seconds(60))
        #expect(api.requests.count == 1)
    }

    @Test("停下时还在路上的读取，回来之后也不再落到页面上")
    func answersThatArriveAfterStoppingAreNotShown() async {
        let api = ScriptedCaseAPI()
        api.hold.isOn = true
        let vm = make(api)
        vm.start()
        #expect(await eventually { api.hold.count == 1 })

        vm.stop()
        api.hold.isOn = false
        api.hold.release()
        #expect(await !eventually(timeout: .milliseconds(100)) { vm.hasHistory })
    }

    @Test("开始是幂等的：多次出现同一节只有一份轮询，不会再多读一遍")
    func startingTwiceStillPollsOnce() async {
        let clock = ManualClock()
        let api = ScriptedCaseAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { vm.hasHistory })
        #expect(await clock.waitForSleepers(1))

        vm.start()
        // 若第二次又开了一份轮询，它会立刻再读一遍；这里等一小会儿，确认没有。
        #expect(await !eventually(timeout: .milliseconds(100)) { api.requests.count > 1 })
        vm.stop()
    }

    @Test("后台暂停、回到前台立刻补读一次")
    func pausingAndResuming() async {
        let clock = ManualClock()
        let api = ScriptedCaseAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { vm.hasHistory })
        #expect(await clock.waitForSleepers(1))

        vm.pause()
        await clock.advance(by: .seconds(60))
        #expect(api.requests.count == 1)

        vm.resume()
        #expect(await eventually { api.requests.count == 2 })
        vm.stop()
    }

    @Test("视图模型被释放后，轮询的计时器也撤掉（一节被折叠时不留下空转的循环）")
    func releasingTheModelEndsThePolling() async {
        let clock = ManualClock()
        let api = ScriptedCaseAPI()
        weak var released: CaseViewModel?
        do {
            let vm = make(api, clock: clock)
            released = vm
            vm.start()
            #expect(await eventually { api.requests.count == 1 })
            #expect(await clock.waitForSleepers(1))
        }
        #expect(await eventually { released == nil })
        #expect(await eventually { clock.sleeperCount == 0 })
    }
}
