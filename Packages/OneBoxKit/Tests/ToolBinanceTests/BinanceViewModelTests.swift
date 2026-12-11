import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

/// 币安页的读取与降级对齐 Web 的 `BinanceView.vue`：有持仓或挂单时每秒读、空闲时每两秒读；并发读取只认最后发出的那一个；
/// 连接断了就继续显示最后一次读到的状态并停用所有操作，而不是把整页撤掉；地址或密钥没法用了就不留旧数字。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BinanceViewModelTests {
    private func make(_ api: ScriptedBinanceAPI, clock: ManualClock = ManualClock()) -> BinanceViewModel {
        BinanceViewModel(api: api, clock: clock)
    }

    private func broken(_ status: String, _ message: String, stats: BinanceStats? = nil) -> BinanceReply {
        makeReply(nil, link: BinanceLink(status: status, message: message), stats: stats)
    }

    private let outdatedReply = BinanceReply(link: okLink, state: .outdated, stats: nil)

    // MARK: 什么都还没有的时候

    @Test("读到之前是加载中：没有状态、没有线、没有失败，也没有任何能下单的东西")
    func nothingBeforeTheFirstRead() {
        let vm = make(ScriptedBinanceAPI())
        #expect(vm.isLoading)
        #expect(vm.state == nil)
        #expect(vm.shown == nil)
        #expect(vm.link == nil)
        #expect(vm.failure.isEmpty)
        #expect(!vm.isDegraded)
        #expect(vm.events.isEmpty)
    }

    @Test("第一次就读失败：写服务器的原话并提示会自动重试，不再是加载中；重试读到之后恢复")
    func firstFailureThenRetry() async {
        let api = ScriptedBinanceAPI()
        api.answer = { .failure(binanceFailure) }
        let vm = make(api)
        await vm.load()
        #expect(vm.failure == "币安服务暂时读不出状态")
        #expect(!vm.isLoading)
        #expect(vm.shown == nil)

        api.answer = { .success(makeReply()) }
        await vm.refresh()
        #expect(vm.failure.isEmpty)
        #expect(vm.shown != nil)
    }

    @Test("第一次失败之后自己会再试：隔两秒再读一次，读到就好了")
    func keepsTryingByItself() async {
        let clock = ManualClock()
        let api = ScriptedBinanceAPI()
        api.answer = { .failure(binanceFailure) }
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await eventually { !vm.failure.isEmpty })
        #expect(await clock.waitForSleepers(1))

        api.answer = { .success(makeReply()) }
        await clock.advance(by: .seconds(2))
        #expect(await eventually { vm.shown != nil })
        #expect(vm.failure.isEmpty)
        vm.stop()
    }

    @Test("读失败而不是服务器的话（不是 ApiError）：用兜底文案，不把内部细节讲给用户")
    func unknownErrorsUseTheFallback() async {
        struct Boom: Error {}
        let vm = BinanceViewModel(api: ThrowingAPI(error: Boom()), clock: ManualClock())
        await vm.load()
        #expect(vm.failure == Messages.fallbackFailure)
    }

    // MARK: 一切正常

    @Test("读到了：状态、线、统计都在，没有失败；接口只问了一次")
    func loads() async {
        let api = ScriptedBinanceAPI()
        let state = holdingState()
        api.answer = { .success(makeReply(state, stats: makeStats())) }
        let vm = make(api)
        await vm.load()
        #expect(vm.state == state)
        #expect(vm.shown == state)
        #expect(vm.link == okLink)
        #expect(vm.stats == makeStats())
        #expect(vm.failure.isEmpty)
        #expect(!vm.isLoading)
        #expect(!vm.isDegraded)
        #expect(api.calls == 1)
    }

    @Test("事件按云服务给的顺序（新的在前）；没有事件时没有这一节")
    func events() async {
        let api = ScriptedBinanceAPI()
        let vm = make(api)
        await vm.load()
        #expect(vm.events == sampleEvents)

        api.answer = { .success(makeReply(makeState(events: []))) }
        await vm.load()
        #expect(vm.events.isEmpty)
    }

    @Test("云服务说现在不能下单：原因就在状态里，页面摆在最前面")
    func problemIsInTheState() async {
        let api = ScriptedBinanceAPI()
        let problem = BinanceProblem(code: "one_way_mode", message: "账户是单向持仓模式，云服务需要双向持仓")
        api.answer = { .success(makeReply(makeState(problem: problem))) }
        let vm = make(api)
        await vm.load()
        #expect(vm.shown?.problem == problem)
    }

    // MARK: 卡片的顺序

    @Test(
        "手上有仓位的那一边先出现：只有空头开了仓、多头没有时空头在前，其余一律多头在前；只挂着单、还没成交的不算",
        arguments: [
            ("什么都没开", makeState(), [BinanceSide.long, .short]),
            ("只有多头持仓", holdingState(), [.long, .short]),
            ("只有空头持仓", holdingState(side: .short), [.short, .long]),
            (
                "两边都持仓",
                makeState(
                    long: makeSide(position: makePosition(side: .long)),
                    short: makeSide(position: makePosition(side: .short))),
                [.long, .short]
            ),
            ("只有空头挂着单", pendingState(side: .short), [.long, .short]),
            (
                "空头持仓而多头挂着单",
                makeState(long: pendingState().long, short: holdingState(side: .short).short), [.short, .long]
            ),
        ])
    func cardOrder(_ name: String, state: BinanceState, expected: [BinanceSide]) async {
        let api = ScriptedBinanceAPI()
        api.answer = { .success(makeReply(state)) }
        let vm = make(api)
        await vm.load()
        #expect(vm.order == expected, "\(name)")
    }

    @Test("空头单独开仓时升到前面，多头也有了仓就退回去")
    func theShortMovesUpAndBackDown() async {
        let api = ScriptedBinanceAPI()
        let vm = make(api)
        await vm.load()
        #expect(vm.order == [.long, .short])
        api.answer = { .success(makeReply(holdingState(side: .short))) }
        await vm.load()
        #expect(vm.order == [.short, .long])
        api.answer = {
            .success(makeReply(makeState(long: holdingState().long, short: holdingState(side: .short).short)))
        }
        await vm.load()
        #expect(vm.order == [.long, .short])
    }

    // MARK: 轮询节奏

    @Test("节奏与 Web 一致：有持仓或挂单每秒读，空闲每两秒读")
    func intervalsMatchTheWeb() {
        #expect(BinanceViewModel.busyInterval == .seconds(1))
        #expect(BinanceViewModel.idleInterval == .seconds(2))
    }

    @Test("什么都没开：隔两秒读一次，差一毫秒也不读")
    func idleReadsEveryTwoSeconds() async {
        let clock = ManualClock()
        let api = ScriptedBinanceAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .milliseconds(1999))
        #expect(api.calls == 1)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.calls == 2 })
        vm.stop()
    }

    @Test("有持仓：每秒读一次")
    func busyReadsEverySecond() async {
        let clock = ManualClock()
        let api = ScriptedBinanceAPI()
        api.answer = { .success(makeReply(holdingState())) }
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .milliseconds(999))
        #expect(api.calls == 1)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.calls == 2 })
        vm.stop()
    }

    @Test("下了单就加快，单没了就放慢")
    func speedsUpAndSlowsDown() async {
        let clock = ManualClock()
        let api = ScriptedBinanceAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))

        api.answer = { .success(makeReply(pendingState())) }
        await clock.advance(by: .seconds(2))
        #expect(await eventually { api.calls == 2 })
        #expect(await eventually { vm.state == pendingState() })
        #expect(await clock.waitForSleepers(1))

        // 现在有挂单：每秒一次。
        api.answer = { .success(makeReply(makeState())) }
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.calls == 3 })
        #expect(await eventually { vm.state == makeState() })
        #expect(await clock.waitForSleepers(1))

        // 单没了：回到每两秒一次，一秒之后还不读。
        await clock.advance(by: .seconds(1))
        #expect(api.calls == 3)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.calls == 4 })
        vm.stop()
    }

    // MARK: 线上有问题

    @Test("还没配置：线上有话，没有状态可摆；说明里写着该去哪里改")
    func notConfigured() async {
        let api = ScriptedBinanceAPI()
        api.answer = { .success(self.broken(BinanceLink.notConfigured, "还没有配置云服务：请到「系统管理」的「币安」组填写。")) }
        let vm = make(api)
        await vm.load()
        #expect(vm.link?.status == BinanceLink.notConfigured)
        #expect(vm.link?.message == "还没有配置云服务：请到「系统管理」的「币安」组填写。")
        #expect(vm.shown == nil)
        #expect(!vm.isLoading, "线上有话就不再是加载中")
        #expect(vm.isDegraded)
    }

    @Test("连不上云服务时账本的统计照常在")
    func statsSurviveABrokenLink() async {
        let api = ScriptedBinanceAPI()
        api.answer = { .success(self.broken("unreachable", "连不上云服务", stats: makeStats())) }
        let vm = make(api)
        await vm.load()
        #expect(vm.stats == makeStats())
        #expect(vm.shown == nil)
    }

    @Test("云服务版本比页面旧：说清楚，不去解释它不认得的状态；也不照它下单")
    func cloudIsOlderThanThePage() async {
        let api = ScriptedBinanceAPI()
        api.answer = { .success(self.outdatedReply) }
        let vm = make(api)
        await vm.load()
        #expect(vm.link?.status == BinanceLink.failed)
        #expect(vm.link?.message.contains("版本比页面旧") == true)
        #expect(vm.shown == nil)
        #expect(vm.failure.isEmpty)
    }

    @Test("云服务变旧时留着最后一次认得的状态，并停用所有操作")
    func olderCloudKeepsTheLastStateAndBlocks() async {
        let api = ScriptedBinanceAPI()
        let vm = make(api)
        await vm.load()
        api.answer = { .success(self.outdatedReply) }
        await vm.load()
        #expect(vm.link?.message.contains("版本比页面旧") == true)
        #expect(vm.state == makeState())
        expectBlocked(vm.shown)
    }

    @Test("线断了：留着最后一次的数字，写明数字不是最新的，操作一律停用；回来之后自动恢复")
    func keepsTheLastNumbersWhileTheLinkIsDown() async {
        let api = ScriptedBinanceAPI()
        let vm = make(api)
        await vm.load()
        #expect(vm.shown?.long.actions.open.allowed == true)
        api.answer = { .success(self.broken("unreachable", "连不上云服务")) }
        await vm.load()
        #expect(vm.link?.message == "连不上云服务")
        #expect(vm.shown?.market?.last == 612.34)
        #expect(vm.isDegraded)
        expectBlocked(vm.shown)

        api.answer = { .success(makeReply()) }
        await vm.load()
        #expect(vm.link == okLink)
        #expect(!vm.isDegraded)
        #expect(vm.shown?.long.actions.open.allowed == true)
    }

    @Test("连不上 OneBox 本身也一样：留着数字，写刷新失败，操作停用；读到之后恢复")
    func keepsTheLastNumbersWhenOneBoxCannotBeReached() async {
        let api = ScriptedBinanceAPI()
        let vm = make(api)
        await vm.load()
        api.answer = { .failure(ApiError(status: 0, message: Messages.networkFailure)) }
        await vm.load()
        #expect(vm.failure == "网络连接失败，请检查网络后重试")
        #expect(vm.shown?.market?.last == 612.34)
        expectBlocked(vm.shown)

        api.answer = { .success(makeReply()) }
        await vm.load()
        #expect(vm.failure.isEmpty)
        #expect(vm.shown?.long.actions.open.allowed == true)
    }

    @Test(
        "地址或密钥没法用了：旧地址上读到的数字不再摆着",
        arguments: [BinanceLink.notConfigured, BinanceLink.invalidConfig])
    func unusableAddressDropsTheState(status: String) async {
        let api = ScriptedBinanceAPI()
        let vm = make(api)
        await vm.load()
        #expect(vm.shown != nil)
        api.answer = { .success(self.broken(status, "云服务的设置变了")) }
        await vm.load()
        #expect(vm.shown == nil)
        #expect(vm.state == nil)
        #expect(vm.link?.message == "云服务的设置变了")
    }

    @Test(
        "别的线上问题（连不上、被拒、回应不对、云服务出错）不清状态",
        arguments: ["unreachable", "rejected", "bad_reply", "failed"])
    func otherLinkProblemsKeepTheState(status: String) async {
        let api = ScriptedBinanceAPI()
        let vm = make(api)
        await vm.load()
        api.answer = { .success(self.broken(status, "出了问题")) }
        await vm.load()
        #expect(vm.state == makeState())
    }

    @Test("数据断了（stale）是云服务自己说的，不是页面的降级：状态原样，操作由云服务的判断决定")
    func staleIsTheCloudsOwnWord() async {
        let api = ScriptedBinanceAPI()
        api.answer = { .success(makeReply(holdingState(stale: true))) }
        let vm = make(api)
        await vm.load()
        #expect(!vm.isDegraded)
        #expect(vm.shown?.stale == true)
        #expect(vm.shown == holdingState(stale: true))
    }

    // MARK: 统计

    @Test("后来的回应没有统计就保留已有的；有了新的就换上")
    func statsKeepTheLastOne() async {
        let api = ScriptedBinanceAPI()
        api.answer = { .success(makeReply(stats: makeStats(total: 12.5))) }
        let vm = make(api)
        await vm.load()
        #expect(vm.stats?.total.pnl == 12.5)
        api.answer = { .success(makeReply(stats: nil)) }
        await vm.load()
        #expect(vm.stats?.total.pnl == 12.5, "账本还没开始记或这次没给，不把统计撤掉")
        api.answer = { .success(makeReply(stats: makeStats(total: 20))) }
        await vm.load()
        #expect(vm.stats?.total.pnl == 20)
    }

    // MARK: 并发与取消

    @Test("两次读取重叠时只认最后发出的那一次：先发出的旧答案晚到，不盖掉新的")
    func theNewestReadWins() async {
        let api = ScriptedBinanceAPI()
        let older = makeReply(makeState(symbol: "OLDUSDT"))
        let newer = makeReply(makeState(symbol: "NEWUSDT"))
        api.answer = { [unowned api] in .success(api.calls == 1 ? older : newer) }
        api.firstCallHold.isOn = true
        let vm = make(api)

        let first = Task { await vm.load() }
        #expect(await eventually { api.firstCallHold.count == 1 })
        await vm.load()
        #expect(vm.state?.symbol == "NEWUSDT")

        api.firstCallHold.release()
        await first.value
        #expect(vm.state?.symbol == "NEWUSDT")
        #expect(api.calls == 2)
    }

    @Test("晚到的失败也不能盖掉更新的成功")
    func aLateFailureDoesNotContradictANewerSuccess() async {
        let api = ScriptedBinanceAPI()
        api.answer = { [unowned api] in api.calls == 1 ? .failure(binanceFailure) : .success(makeReply()) }
        api.firstCallHold.isOn = true
        let vm = make(api)

        let first = Task { await vm.load() }
        #expect(await eventually { api.firstCallHold.count == 1 })
        await vm.load()
        #expect(vm.shown != nil)

        api.firstCallHold.release()
        await first.value
        #expect(vm.failure.isEmpty)
        #expect(vm.shown != nil)
    }

    @Test("读取被取消（离开页面时）不是失败：第一次读被取消还是加载中，已有的数据也不动")
    func cancellationIsNotAFailure() async {
        let api = ScriptedBinanceAPI()
        api.throwsCancellation = true
        let vm = make(api)
        await vm.load()
        #expect(vm.isLoading)
        #expect(vm.failure.isEmpty)

        api.throwsCancellation = false
        await vm.load()
        api.throwsCancellation = true
        await vm.load()
        #expect(vm.shown != nil)
        #expect(vm.failure.isEmpty)
    }

    // MARK: 开始、暂停与刷新

    @Test("开始是幂等的：页面再出现一次不会多开一路轮询")
    func startIsIdempotent() async {
        let clock = ManualClock()
        let api = ScriptedBinanceAPI()
        let vm = make(api, clock: clock)
        vm.start()
        vm.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))
        #expect(clock.sleeperCount == 1)
        vm.stop()
    }

    @Test("进了后台不轮询，回到前台立刻补读一次")
    func pausesInTheBackground() async {
        let clock = ManualClock()
        let api = ScriptedBinanceAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))

        vm.pause()
        await clock.advance(by: .seconds(600))
        #expect(api.calls == 1)

        vm.resume()
        #expect(await eventually { api.calls == 2 })
        vm.stop()
    }

    @Test("停了再开始：重新轮询")
    func startAfterStopPollsAgain() async {
        let api = ScriptedBinanceAPI()
        let vm = make(api)
        vm.start()
        #expect(await eventually { api.calls == 1 })
        vm.stop()
        vm.start()
        #expect(await eventually { api.calls == 2 })
        vm.stop()
    }

    @Test("重试并入正在跑的那次读取，不多发一个请求")
    func refreshJoinsTheReadInFlight() async {
        let api = ScriptedBinanceAPI()
        api.hold.isOn = true
        let vm = make(api)
        vm.start()
        #expect(await eventually { api.hold.count == 1 })

        let refresh = Task { await vm.refresh() }
        // 并入的话不会有第二个请求；另发一个的话它也会停在闸前，给它一小会儿露出来。
        #expect(await eventually(timeout: .milliseconds(200)) { api.calls > 1 } == false)
        api.hold.release()
        await refresh.value
        #expect(api.calls == 1)
        #expect(vm.shown != nil)
        vm.stop()
    }

    @Test("没开始轮询时重试也读：直接读一次")
    func refreshWithoutPolling() async {
        let api = ScriptedBinanceAPI()
        let vm = make(api)
        await vm.refresh()
        #expect(api.calls == 1)
        #expect(vm.shown != nil)
    }

    // MARK: 辅助

    private func expectBlocked(_ state: BinanceState?, sourceLocation: SourceLocation = #_sourceLocation) {
        guard let state else {
            Issue.record("应该有状态", sourceLocation: sourceLocation)
            return
        }
        let blocked = BinanceAction(allowed: false, reason: BinanceMessages.blockedReason)
        for side in BinanceSide.allCases {
            let actions = state[side].actions
            #expect(actions.open == blocked, sourceLocation: sourceLocation)
            #expect(actions.add == blocked, sourceLocation: sourceLocation)
            #expect(actions.cancel == blocked, sourceLocation: sourceLocation)
            #expect(actions.tp == blocked, sourceLocation: sourceLocation)
        }
    }
}

/// ThrowingAPI 总是抛同一个错：验证「不是 ApiError」的失败怎么对用户说。
private struct ThrowingAPI: BinanceStateAPI, BinanceTradeAPI {
    let error: any Error

    func state() async throws -> BinanceReply { throw error }
    func open(_ request: BinanceOpenRequest) async throws -> BinanceReply { throw error }
    func add(_ request: BinanceAddRequest) async throws -> BinanceReply { throw error }
    func cancel(_ request: BinanceCancelRequest) async throws -> BinanceReply { throw error }
    func setTp(_ request: BinanceTpRequest) async throws -> BinanceReply { throw error }
}

@MainActor
struct BinanceBlockedStateTests {
    @Test("停用操作只动按钮：持仓、挂单、行情、事件原样，表单里填到一半的东西不会丢")
    func blockingKeepsEverythingButTheActions() {
        let state = makeState(
            long: makeSide(position: makePosition(), entry: makeEntry()),
            short: makeSide(entry: makeEntry(side: .short)))
        let blocked = state.blocking(reason: "不能下单")
        #expect(blocked.long.position == state.long.position)
        #expect(blocked.long.entry == state.long.entry)
        #expect(blocked.short.entry == state.short.entry)
        #expect(blocked.market == state.market)
        #expect(blocked.events == state.events)
        #expect(blocked.margin == state.margin)
        #expect(blocked.long.actions == .blocked("不能下单"))
        #expect(blocked.short.actions == .blocked("不能下单"))
    }
}
