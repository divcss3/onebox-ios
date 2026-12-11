import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// 进程表的读取、排序、搜索与轮询，逐条对应 Web 的 `ProcessTable.test.ts`。
/// 时限是兜底：这里的假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ProcessViewModelTests {
    private let moment = Date(timeIntervalSince1970: 1_796_722_215)

    private func make(
        _ api: ScriptedProcessAPI, pageInterval: Duration = .seconds(3), clock: ManualClock = ManualClock()
    ) -> ProcessViewModel {
        let moment = moment
        return ProcessViewModel(api: api, pageInterval: pageInterval, clock: clock, now: { moment })
    }

    private func query(_ sort: ProcessSort = .cpu, _ q: String = "") -> ProcessQuery {
        ProcessQuery(sort: sort, q: q)
    }

    private let latestList = makeProcessList([makeProcess(5, name: "latest")])

    // MARK: 第一次读之前与读失败

    @Test("读到之前什么都没有：没有列表、没有失败、没有时刻；默认按 CPU 排、没有搜索词")
    func nothingBeforeTheFirstRead() {
        let vm = make(ScriptedProcessAPI())
        #expect(vm.list == nil)
        #expect(vm.failure == "")
        #expect(vm.loadedAt == nil)
        #expect(vm.sort == .cpu)
        #expect(vm.query == "")
    }

    @Test("第一次读：按 CPU 排序、不带搜索词、取 20 行，记下读到的时刻")
    func firstReadAsksForTheBusiestTwenty() async {
        let api = ScriptedProcessAPI()
        let vm = make(api)
        await vm.refresh()
        #expect(api.requests == [query()])
        #expect(api.limits == [20])
        #expect(vm.list == sampleProcessList)
        #expect(vm.loadedAt == moment)
        #expect(vm.failure == "")
    }

    @Test("第一次就失败：写下服务器的原话，没有列表；重试读到后清掉失败")
    func firstReadFailureThenRetry() async {
        let api = ScriptedProcessAPI()
        api.answer = { _ in .failure(networkDown) }
        let vm = make(api)
        await vm.refresh()
        #expect(vm.failure == "网络连接失败，请检查网络后重试")
        #expect(vm.list == nil)

        api.answer = { _ in .success(sampleProcessList) }
        await vm.refresh()
        #expect(vm.failure == "")
        #expect(vm.list == sampleProcessList)
    }

    @Test("之后某次读失败：留着上一次的列表和它的时刻，写下原因")
    func laterFailureKeepsTheLastListAndWhenItWasRead() async {
        let api = ScriptedProcessAPI()
        let vm = make(api)
        await vm.refresh()
        api.answer = { _ in .failure(ApiError(status: 502, message: "服务暂时不可用（HTTP 502）")) }

        await vm.refresh()

        #expect(vm.failure == "服务暂时不可用（HTTP 502）")
        #expect(vm.list == sampleProcessList)
        #expect(vm.loadedAt == moment)
    }

    @Test("不是服务器说的失败用兜底的话，不把内部的报错原样写出来")
    func aStrayErrorGetsTheFallbackWords() async {
        struct Boom: Error, CustomStringConvertible { let description = "x is not a function" }
        struct Throwing: ProcessAPI {
            func processes(_ query: ProcessQuery, limit: Int) async throws -> ProcessList { throw Boom() }
        }
        let vm = ProcessViewModel(api: Throwing(), clock: ManualClock())
        await vm.refresh()
        #expect(!vm.failure.isEmpty)
        #expect(!vm.failure.contains("x is not a function"))
    }

    @Test("读取被取消不算失败：请求在取消之后才以失败收场，也不写失败")
    func aCancelledReadIsNotAFailure() async {
        let api = ScriptedProcessAPI()
        let vm = make(api)
        await vm.refresh()
        api.answer = { _ in .failure(networkDown) }
        api.hold.isOn = true
        let read = Task { await vm.refresh() }
        #expect(await eventually { api.hold.count == 1 })
        read.cancel()
        api.hold.release()
        await read.value
        #expect(vm.failure == "")
        #expect(vm.list == sampleProcessList)
    }

    @Test("接口抛出 CancellationError 而任务并没有被取消：也不算失败，列表原样留着")
    func aStrayCancellationErrorIsNotAFailure() async {
        let api = ScriptedProcessAPI()
        let vm = make(api)
        await vm.refresh()
        api.throwsCancellation = true
        await vm.refresh()
        #expect(vm.failure == "")
        #expect(vm.list == sampleProcessList)
    }

    @Test("没有匹配的进程：列表是空的，匹配数是零，不是失败")
    func noMatchIsAnEmptyListNotAFailure() async {
        let api = ScriptedProcessAPI()
        api.answer = { _ in .success(makeProcessList([], total: 120, matched: 0)) }
        let vm = make(api)
        await vm.refresh()
        #expect(vm.list?.processes.isEmpty == true)
        #expect(vm.list?.matched == 0)
        #expect(vm.failure == "")
    }

    // MARK: 排序与搜索

    @Test("换排序：按新的顺序再问一次；答案到之前旧列表照旧显示")
    func changingTheSortAsksAgainAndKeepsTheOldListMeanwhile() async {
        let api = ScriptedProcessAPI()
        let latest = latestList
        api.answer = { $0.sort == .mem ? .success(latest) : .success(sampleProcessList) }
        let vm = make(api)
        await vm.refresh()
        api.hold.isOn = true

        let reload = vm.setSort(.mem)
        #expect(vm.sort == .mem)
        #expect(vm.list == sampleProcessList)
        #expect(await eventually { api.hold.count == 1 })
        api.hold.isOn = false
        api.hold.release()
        await reload?.value

        #expect(api.requests == [query(.cpu), query(.mem)])
        #expect(vm.list == latestList)
    }

    @Test("选中已经选着的排序：什么都不发生")
    func choosingTheCurrentSortDoesNothing() async {
        let api = ScriptedProcessAPI()
        let vm = make(api)
        await vm.refresh()

        let reload = vm.setSort(.cpu)

        #expect(reload == nil)
        #expect(api.requests.count == 1)
    }

    @Test("搜索：搜索词交给服务器，两头的空白去掉；输入框里仍是敲进去的原文")
    func searchTrimsTheWordSentToTheServer() async {
        let api = ScriptedProcessAPI()
        let vm = make(api)
        await vm.refresh()

        await vm.setQuery("  nginx ")?.value

        #expect(api.requests.last == query(.cpu, "nginx"))
        #expect(vm.query == "  nginx ")
    }

    @Test("去掉两头空白后没变的输入不重新问：末尾多敲一个空格、清空后的空白都不算")
    func aChangeThatTrimsAwayDoesNotAskAgain() async {
        let api = ScriptedProcessAPI()
        let vm = make(api)
        await vm.refresh()
        await vm.setQuery("nginx")?.value
        #expect(api.requests.count == 2)

        #expect(vm.setQuery("nginx ") == nil)
        #expect(vm.setQuery(" nginx") == nil)
        #expect(api.requests.count == 2)

        await vm.setQuery("")?.value
        #expect(api.requests.count == 3)
        #expect(vm.setQuery("   ") == nil)
        #expect(api.requests.count == 3)
    }

    @Test("搜索词最多 64 个字符，按字符而不是字节算：进程名可以是中文")
    func theQueryIsClampedToSixtyFourCharacters() async {
        let api = ScriptedProcessAPI()
        let vm = make(api)
        await vm.refresh()

        await vm.setQuery(String(repeating: "进", count: 100))?.value

        #expect(vm.query.unicodeScalars.count == 64)
        #expect(api.requests.last?.q.unicodeScalars.count == 64)
    }

    @Test("同时只有一个请求在途，不管输入多快；答案和现在要的对不上就丢掉，立刻按最新的再问，以最新的收尾")
    func oneRequestInFlightAndTheLatestAskWins() async {
        let api = ScriptedProcessAPI()
        let latest = latestList
        api.answer = { $0 == ProcessQuery(sort: .pid, q: "a") ? .success(latest) : .success(sampleProcessList) }
        api.hold.isOn = true
        let vm = make(api)
        vm.start()
        #expect(await eventually { api.hold.count == 1 })

        let changes = [vm.setSort(.mem), vm.setSort(.pid), vm.setQuery("a")]
        for _ in 0..<20 { await Task.yield() }
        #expect(api.requests.count == 1, "这三次改动并进了在途的那一次，没有各发一个请求")

        api.hold.releaseFirst()
        #expect(await eventually { api.requests.count == 2 })
        api.hold.isOn = false
        api.hold.release()
        for change in changes { await change?.value }

        #expect(api.requests == [query(.cpu), query(.pid, "a")])
        #expect(vm.list == latestList)
        vm.stop()
    }

    @Test("请求在途时条件变了，这次以失败收场的答案也丢掉，不写失败")
    func aFailureForAnOutdatedQuestionIsDropped() async {
        let api = ScriptedProcessAPI()
        api.answer = { $0.sort == .cpu ? .failure(networkDown) : .success(sampleProcessList) }
        api.hold.isOn = true
        let vm = make(api)
        vm.start()
        #expect(await eventually { api.hold.count == 1 })

        let change = vm.setSort(.mem)
        api.hold.releaseFirst()
        #expect(await eventually { api.requests.count == 2 })
        api.hold.isOn = false
        api.hold.release()
        await change?.value

        #expect(vm.failure == "")
        #expect(vm.list == sampleProcessList)
        vm.stop()
    }

    // MARK: 轮询

    @Test("页面每秒刷新一次时，进程表也不比每三秒更勤：每次都要让服务器扫一遍进程")
    func neverFasterThanEveryThreeSeconds() async {
        let clock = ManualClock()
        let api = ScriptedProcessAPI()
        let vm = make(api, pageInterval: .seconds(1), clock: clock)
        vm.start()
        #expect(await eventually { api.requests.count == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .milliseconds(2999))
        #expect(api.requests.count == 1)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.requests.count == 2 })
        vm.stop()
    }

    @Test("页面的节奏比三秒慢，就跟着页面的节奏")
    func goesAlongWithASlowerPace() async {
        let clock = ManualClock()
        let api = ScriptedProcessAPI()
        let vm = make(api, pageInterval: .seconds(10), clock: clock)
        vm.start()
        #expect(await eventually { api.requests.count == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .milliseconds(9999))
        #expect(api.requests.count == 1)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.requests.count == 2 })
        vm.stop()
    }

    @Test("暂停时不再自己读，但换排序仍然照常问；回来立刻补读一次")
    func pausedStillAnswersAChangeOfSort() async {
        let clock = ManualClock()
        let api = ScriptedProcessAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.requests.count == 1 })
        #expect(await clock.waitForSleepers(1))
        vm.pause()
        await clock.advance(by: .seconds(60))
        #expect(api.requests.count == 1)

        await vm.setSort(.pid)?.value
        #expect(api.requests.count == 2)

        vm.resume()
        #expect(await eventually { api.requests.count == 3 })
        vm.stop()
    }

    @Test("离开页面就不再读；开始是幂等的")
    func stopsWhenTheViewIsLeftAndStartIsIdempotent() async {
        let clock = ManualClock()
        let api = ScriptedProcessAPI()
        let vm = make(api, clock: clock)
        vm.start()
        vm.start()
        #expect(await eventually { api.requests.count == 1 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(3))
        #expect(await eventually { api.requests.count == 2 })
        #expect(await clock.waitForSleepers(1))

        vm.stop()
        await clock.advance(by: .seconds(30))

        #expect(api.requests.count == 2)
    }

    @Test("视图模型被释放后，轮询的计时器也撤掉（折叠起来时不再让服务器扫进程）")
    func releasingTheModelEndsThePolling() async {
        let clock = ManualClock()
        let api = ScriptedProcessAPI()
        weak var released: ProcessViewModel?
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
