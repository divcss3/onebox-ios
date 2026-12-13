import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolBinance

/// 开仓、加仓、撤单、改止盈价与一键平仓（会动真钱）的页面行为对齐 Web 的 `BinanceView.vue`：同一刻只做一件事、成功就用回应里的新状态、
/// 失败立刻重读，「不知道有没有执行」要一直留在屏幕上。全部走假接口，不连任何真实服务器。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BinanceTradeViewModelTests {
    private let unsure = "不确定这次操作有没有被云服务接收。请先看页面上的持仓和挂单有没有变化，不要重复点击。"
    private let openLong = BinanceOpenRequest(side: .long, qty: 1, tpUSD: "10.0")

    private func make(_ api: ScriptedBinanceAPI, toasts: ToastCenter = ToastCenter()) -> BinanceViewModel {
        BinanceViewModel(api: api, toasts: toasts, clock: ManualClock())
    }

    /// messages 是屏幕上的提示，按先后。
    private func messages(_ toasts: ToastCenter) -> [String] {
        toasts.toasts.map { "\($0.kind == .error ? "error" : "success"):\($0.message)" }
    }

    // MARK: 成功

    @Test("多头开仓：发出去的就是屏幕上的，提示成功，页面立刻显示这张挂单")
    func opensALong() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { .success(makeReply(pendingState())) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.load()

        await vm.open(openLong)

        #expect(api.trades == [.open(openLong)])
        #expect(messages(toasts) == ["success:已挂出多头开仓单"])
        #expect(vm.state?.long.entry != nil)
        #expect(vm.busy == nil)
        #expect(vm.uncertain.isEmpty)
    }

    @Test("空头开仓：提示写空头，多头那一边不动")
    func opensAShort() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { .success(makeReply(pendingState(side: .short))) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.load()

        await vm.open(BinanceOpenRequest(side: .short, qty: 2, tpUSD: "8.0"))

        #expect(messages(toasts) == ["success:已挂出空头开仓单"])
        #expect(vm.state?.short.entry != nil)
        #expect(vm.state?.long.entry == nil)
    }

    @Test("加仓：不带止盈目标时请求里就没有，提示写加仓单")
    func adds() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { .success(makeReply(pendingState())) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)

        await vm.add(BinanceAddRequest(side: .long, qty: 2))

        #expect(api.trades == [.add(BinanceAddRequest(side: .long, qty: 2))])
        #expect(messages(toasts) == ["success:已挂出多头加仓单"])
    }

    @Test("撤单：只撤这一边，提示写撤销了哪一边的挂单")
    func cancels() async {
        let api = ScriptedBinanceAPI()
        api.answer = { .success(makeReply(pendingState(side: .short))) }
        api.tradeAnswer = { .success(makeReply(makeState())) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.load()
        #expect(vm.state?.short.entry != nil)

        await vm.cancel(BinanceCancelRequest(side: .short))

        #expect(api.trades == [.cancel(BinanceCancelRequest(side: .short))])
        #expect(messages(toasts) == ["success:已撤销空头挂单"])
        #expect(vm.state?.short.entry == nil)
    }

    @Test("改止盈价：提示写新价格，页面显示回应里的价格")
    func setsTheTakeProfit() async {
        let api = ScriptedBinanceAPI()
        let moved = makePosition(tp: makeProtect(price: 618.8))
        api.tradeAnswer = {
            .success(makeReply(makeState(long: makeSide(position: moved, actions: holdingActions))))
        }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)

        await vm.setTp(BinanceTpRequest(side: .long, tpPrice: "618.80"))

        #expect(api.trades == [.setTp(BinanceTpRequest(side: .long, tpPrice: "618.80"))])
        #expect(messages(toasts) == ["success:已把多头的止盈价改为 618.80"])
        #expect(vm.state?.long.position?.tp?.price == 618.8)
    }

    @Test("一键平仓：请求里只有方向，提示写挂出了哪一边的平仓单，页面显示回应里的状态")
    func closes() async {
        let api = ScriptedBinanceAPI()
        let closing = makePosition(side: .short, tp: makeProtect(price: 599.9))
        api.tradeAnswer = {
            .success(makeReply(makeState(short: makeSide(position: closing, actions: holdingActions))))
        }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)

        await vm.close(BinanceCloseRequest(side: .short))

        #expect(api.trades == [.close(BinanceCloseRequest(side: .short))])
        #expect(messages(toasts) == ["success:已挂出空头平仓单"])
        #expect(vm.state?.short.position?.tp?.price == 599.9)
        #expect(vm.busy == nil)
    }

    @Test("成功之后轮询的节奏跟着变：有了挂单就每秒读一次")
    func theCadenceFollowsTheNewState() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { .success(makeReply(pendingState())) }
        let vm = make(api)
        await vm.load()
        #expect(vm.interval == BinanceViewModel.idleInterval)

        await vm.open(openLong)

        #expect(vm.interval == BinanceViewModel.busyInterval)
    }

    // MARK: 忙碌

    @Test("云服务回话之前一直忙着，五种操作各是各的忙法；回了就空闲")
    func busyWhileTheCloudWorks() async {
        for kind in [BinanceBusy.open, .add, .cancel, .tp, .close] {
            let api = ScriptedBinanceAPI()
            api.tradeHold.isOn = true
            let vm = make(api)

            let task = Task { await run(kind, on: vm) }
            #expect(await eventually { api.tradeHold.count == 1 })
            #expect(vm.busy == kind)

            api.tradeHold.release()
            await task.value
            #expect(vm.busy == nil)
        }
    }

    @Test("同一个瞬间点两次也只发一单")
    func sendsOneOrderWhenAskedTwice() async {
        let api = ScriptedBinanceAPI()
        api.tradeHold.isOn = true
        let vm = make(api)

        let first = Task { await vm.open(openLong) }
        let second = Task { await vm.open(openLong) }
        #expect(await eventually { api.tradeHold.count == 1 })
        await second.value
        #expect(api.trades.count == 1)

        api.tradeHold.release()
        await first.value
        #expect(api.trades.count == 1)
    }

    @Test("一件事还在途中，别的操作也不发：两张卡片的单不能搅在一起")
    func onlyOneThingAtATime() async {
        let api = ScriptedBinanceAPI()
        api.tradeHold.isOn = true
        let vm = make(api)

        let first = Task { await vm.open(openLong) }
        #expect(await eventually { api.tradeHold.count == 1 })
        await vm.open(BinanceOpenRequest(side: .short, qty: 1, tpUSD: "5.0"))
        await vm.cancel(BinanceCancelRequest(side: .long))
        await vm.setTp(BinanceTpRequest(side: .long, tpPrice: "618.80"))
        await vm.close(BinanceCloseRequest(side: .long))
        #expect(api.trades == [.open(openLong)])

        api.tradeHold.release()
        await first.value
    }

    // MARK: 在途的读取

    @Test("下单之前就发出去的读取晚到了，也不能把页面退回到下单之前的样子")
    func aStaleReadCannotUndoTheOrder() async {
        let api = ScriptedBinanceAPI()
        api.answer = { [unowned api] in .success(makeReply(api.calls == 1 ? makeState() : pendingState())) }
        api.tradeAnswer = { .success(makeReply(pendingState())) }
        api.firstCallHold.isOn = true
        let vm = make(api)

        let slow = Task { await vm.load() }
        #expect(await eventually { api.firstCallHold.count == 1 })
        await vm.open(openLong)
        #expect(vm.state?.long.entry != nil)

        api.firstCallHold.release()
        await slow.value
        #expect(vm.state?.long.entry != nil)
    }

    @Test("下单之前就发出去的读取失败了，也不能反过来说刚成功的单有问题")
    func aStaleFailureCannotContradictTheOrder() async {
        let api = ScriptedBinanceAPI()
        api.answer = { [unowned api] in api.calls == 1 ? .failure(binanceFailure) : .success(makeReply(pendingState()))
        }
        api.tradeAnswer = { .success(makeReply(pendingState())) }
        api.firstCallHold.isOn = true
        let vm = make(api)

        let slow = Task { await vm.load() }
        #expect(await eventually { api.firstCallHold.count == 1 })
        await vm.open(openLong)

        api.firstCallHold.release()
        await slow.value
        #expect(vm.failure.isEmpty)
        #expect(vm.state?.long.entry != nil)
    }

    // MARK: 被拒绝

    @Test("被拒绝：提示服务器的原话，立刻重读，不算不确定，空闲")
    func aRefusalSaysWhatTheServerSaid() async {
        let api = ScriptedBinanceAPI()
        let words = "币安的数据已经超过 10 秒没更新，暂时不能下单"
        api.tradeAnswer = { .failure(refusal(409, "stale_data", words)) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.load()
        let before = api.calls

        await vm.open(openLong)

        #expect(messages(toasts) == ["error:\(words)"])
        #expect(api.calls == before + 1)
        #expect(vm.uncertain.isEmpty)
        #expect(vm.busy == nil)
    }

    @Test("确定没发出去（云服务连不上）：不算不确定")
    func notSentIsNotUncertain() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { .failure(refusal(502, "cloud_unreachable", "没有发出去，这次操作没有执行。连不上云服务")) }
        let vm = make(api)

        await vm.open(openLong)

        #expect(vm.uncertain.isEmpty)
    }

    @Test("失败之后重读完了才空闲：看清实际情况之前不让再点")
    func staysBusyUntilTheReReadIsDone() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { .failure(refusal(409, "stale_data", "暂时不能下单")) }
        api.hold.isOn = true
        let vm = make(api)

        let task = Task { await vm.open(openLong) }
        #expect(await eventually { api.hold.count == 1 })
        #expect(vm.busy == .open)

        api.hold.release()
        await task.value
        #expect(vm.busy == nil)
    }

    @Test("登录的门被关上时的 401 不弹提示：外壳会处理，这里不再叠一条")
    func aGateRefusalIsSilent() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { .failure(ApiError(status: 401, message: Messages.gateRefused)) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)

        await vm.open(openLong)

        #expect(toasts.toasts.isEmpty)
        #expect(vm.uncertain.isEmpty)
    }

    // MARK: 不知道有没有执行

    @Test("不确定：提示之外，说明一直留在屏幕上，点「知道了」才收起；同时立刻重读让页面反映真实情况")
    func uncertaintyStaysUntilAcknowledged() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { .failure(refusal(502, "cloud_unconfirmed", unsure)) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.load()
        let before = api.calls

        await vm.open(openLong)

        #expect(vm.uncertain == unsure)
        #expect(api.calls == before + 1)
        // 提示几秒就没了，说明还在。
        toasts.clear()
        #expect(vm.uncertain == unsure)

        vm.dismissUncertainty()
        #expect(vm.uncertain.isEmpty)
    }

    @Test("几种不确定：云服务说不知道、云服务半路出错、网关回了错误页")
    func theUncertainKinds() async {
        let errors: [ApiError] = [
            refusal(502, "unconfirmed", "币安没有及时回应，开仓单是否成功还不确定"),
            refusal(502, "cloud_failed", "云服务没有按预期处理这次操作，不确定它有没有执行"),
            ApiError(status: 502, message: "服务暂时不可用（HTTP 502）"),
        ]
        for error in errors {
            let api = ScriptedBinanceAPI()
            api.tradeAnswer = { .failure(error) }
            let vm = make(api)
            await vm.open(openLong)
            #expect(!vm.uncertain.isEmpty, "\(error.message)")
        }
    }

    @Test("连接断了或等得太久：请求可能已经发出，算不确定，写「可能已经执行」")
    func aLostConnectionIsUncertain() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { .failure(ApiError(status: 0, message: "请求超时，请稍后重试")) }
        let vm = make(api)

        await vm.open(openLong)

        #expect(vm.uncertain.contains("可能已经执行"))
    }

    @Test("请求被取消：不弹提示，但已经发出去的单仍可能到达，算不确定")
    func cancellationIsQuietButUncertain() async {
        let api = ScriptedBinanceAPI()
        api.tradeThrowsCancellation = true
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)

        await vm.open(openLong)

        #expect(toasts.toasts.isEmpty)
        #expect(vm.uncertain == BinanceMessages.noAnswer)
    }

    @Test("之后一次确定的拒绝不能冲掉它：第一次的疑问还没有解开")
    func aLaterCertainRefusalDoesNotWipeTheDoubt() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { [unowned api] in
            api.trades.count == 1
                ? .failure(refusal(502, "cloud_unconfirmed", unsure))
                : .failure(refusal(409, "entry_pending", "有一张开仓单还没成交"))
        }
        let vm = make(api)

        await vm.open(openLong)
        #expect(vm.uncertain == unsure)
        await vm.open(openLong)

        #expect(vm.uncertain == unsure)
    }

    @Test("之后有一次操作成功，疑问自己消失")
    func goesAwayOnceAnActionGoesThrough() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { [unowned api] in
            api.trades.count == 1
                ? .failure(refusal(502, "cloud_unconfirmed", unsure)) : .success(makeReply(pendingState()))
        }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)

        await vm.open(openLong)
        #expect(!vm.uncertain.isEmpty)
        toasts.clear()
        await vm.open(openLong)

        #expect(vm.uncertain.isEmpty)
        #expect(messages(toasts) == ["success:已挂出多头开仓单"])
    }

    @Test("改止盈价没有回音：同样不知道有没有成功")
    func aTakeProfitWithoutAnAnswer() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { .failure(ApiError(status: 0, message: "请求超时，请稍后重试")) }
        let vm = make(api)

        await vm.setTp(BinanceTpRequest(side: .long, tpPrice: "618.80"))

        #expect(vm.uncertain.contains("可能已经执行"))
    }

    @Test("一键平仓没有回音：同样不知道有没有成功，不要重复点")
    func aCloseWithoutAnAnswer() async {
        let api = ScriptedBinanceAPI()
        api.tradeAnswer = { .failure(ApiError(status: 0, message: "请求超时，请稍后重试")) }
        let vm = make(api)

        await vm.close(BinanceCloseRequest(side: .short))

        #expect(vm.uncertain.contains("可能已经执行"))
    }

    // MARK: 辅助

    private func run(_ kind: BinanceBusy, on vm: BinanceViewModel) async {
        switch kind {
        case .open: await vm.open(openLong)
        case .add: await vm.add(BinanceAddRequest(side: .long, qty: 1))
        case .cancel: await vm.cancel(BinanceCancelRequest(side: .long))
        case .tp: await vm.setTp(BinanceTpRequest(side: .long, tpPrice: "618.80"))
        case .close: await vm.close(BinanceCloseRequest(side: .long))
        }
    }
}
