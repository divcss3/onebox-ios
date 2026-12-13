import Foundation
import Testing

@testable import ToolBinance

/// 下单表单此刻的样子对齐 Web 的 `OrderForm.vue`（与它的 `OrderForm.test.ts` 同一批用例）：
/// 数量 0.5 张起、一格 0.5 张，止盈金额一格 0.5 美元，两项都收在账户与持仓允许的范围里；空仓是开仓、有持仓是加仓；
/// 加仓只有数量一根滑块，沿用持仓现在的止盈目标，请求里不带这一项。
struct BinanceOrderFormTests {
    private func form(
        _ state: BinanceState = makeState(), side: BinanceSide = .long, busy: BinanceBusy? = nil,
        draft: BinanceOrderDraft = BinanceOrderDraft()
    ) -> BinanceOrderForm {
        BinanceOrderForm(state: state, side: side, busy: busy, draft: draft)
    }

    /// holding 是 `side` 方向持有 `qty` 张、止盈目标 `target` 美元的状态；另一个方向空仓。
    private func holding(qty: Double = 4, target: Double = 15, side: BinanceSide = .long) -> BinanceState {
        let held = makeSide(position: makePosition(side: side, qty: qty, tpUSD: target), actions: holdingActions)
        return makeState(long: side == .long ? held : makeSide(), short: side == .short ? held : makeSide())
    }

    private func draft(qty: Double = 1, profit: Double = 5) -> BinanceOrderDraft {
        BinanceOrderDraft(qty: qty, profit: profit)
    }

    // MARK: 开仓

    @Test("数量从 0.5 张到账户开得了的数，向下收到 0.5 的网格；说明里写着最多几张")
    func offersAQuantityUpToTheLimit() {
        let open = form(makeState(maxQty: 8.25))
        #expect(open.maxQty == 8)
        #expect(open.quantityTail.contains("最多 8（"))
        #expect(form(makeState(maxQty: 8.5)).maxQty == 8.5)
    }

    @Test("金额从 5 美元起，写一位小数；数量从 1 张起")
    func startsAtFiveDollarsAndOneLot() {
        let open = form()
        #expect(open.qty == 1)
        #expect(open.profit == 5)
        #expect(open.profitValue == "5.0")
        #expect(open.profitSpeech == "5.0 美元")
        #expect(!open.isAdding)
    }

    @Test("金额最远到每张 10 美元：数量越多够得越远")
    func profitReachesTenDollarsForEveryLot() {
        let state = makeState(maxQty: 8)
        #expect(form(state, draft: draft(qty: 0.5)).maxProfit == 5)
        #expect(form(state, draft: draft(qty: 1)).maxProfit == 10)
        #expect(form(state, draft: draft(qty: 4)).maxProfit == 40)
        #expect(form(state, draft: draft(qty: 8)).maxProfit == 80)
    }

    @Test("数量减少、够不着原来的金额时把金额收回来；数量再调回去，金额不会自己回到原来")
    func pullsTheAmountBack() {
        let state = makeState(maxQty: 8)
        var typed = draft(qty: 8, profit: 60)
        #expect(form(state, draft: typed).profit == 60)

        typed.qty = 2
        // 这一帧先收进去，草稿随后由 `fit` 追上。
        let smaller = form(state, draft: typed)
        #expect(smaller.profit == 20)
        typed.fit(maxQty: smaller.maxQty, maxProfit: smaller.maxProfit)
        #expect(typed.profit == 20)

        typed.qty = 8
        #expect(form(state, draft: typed).profit == 20)
    }

    @Test("账户能开的数量变少了，数量收回到新的上限；上限之内的不动")
    func pullsTheQuantityBack() {
        var typed = draft(qty: 8)
        let state = makeState(maxQty: 5)
        let fitted = form(state, draft: typed)
        #expect(fitted.qty == 5)
        typed.fit(maxQty: fitted.maxQty, maxProfit: fitted.maxProfit)
        #expect(typed.qty == 5)

        var inside = draft(qty: 2, profit: 7)
        inside.fit(maxQty: 5, maxProfit: 50)
        #expect(inside == draft(qty: 2, profit: 7))
    }

    @Test("连最小的一档（0.5 张）也开不了时：滑块收在下限，说明里写最多 0，没法下单")
    func noRoomForEvenTheSmallestStep() {
        for maxQty in [0, 0.4] {
            let none = form(makeState(maxQty: maxQty))
            #expect(!none.hasRoom, "\(maxQty)")
            #expect(none.maxQty == BinanceQuantity.minimum)
            // 整句比较：「最多 0.5」也包含「最多 0」。
            #expect(none.quantityTail == " 张，最多 0（1 张 = 1 QQQ）")
            #expect(!none.isReady)
        }
    }

    @Test("账户正好还能开 0.5 张：有余量，数量与金额都收到最小，仍能下单")
    func exactlyOneStepLeft() {
        let last = form(makeState(maxQty: 0.5))
        #expect(last.hasRoom)
        #expect(last.maxQty == 0.5)
        #expect(last.qty == 0.5)
        #expect(last.quantityTail == " 张，最多 0.5（1 张 = 1 QQQ）")
        #expect(last.confirmTitle == "确认做多 0.5 张，盈 5.0 美元平仓")
        #expect(last.isReady)
    }

    @Test("空头的表单只开空头")
    func theShortForm() {
        let short = form(side: .short, draft: draft(qty: 2, profit: 8))
        #expect(short.startTitle == "做空挂单")
        #expect(short.confirmTitle == "确认做空 2 张，盈 8.0 美元平仓")
        #expect(short.request() == .open(BinanceOpenRequest(side: .short, qty: 2, tpUSD: "8.0")))
    }

    @Test("按钮上的字：第一步是挂单，第二步把要下的单写全")
    func titles() {
        let open = form()
        #expect(open.startTitle == "做多挂单")
        #expect(open.confirmTitle == "确认做多 1 张，盈 5.0 美元平仓")
    }

    @Test("发出去的就是屏幕上写的：数量与金额原样")
    func requestsWhatWasOnTheScreen() {
        let open = form(draft: draft(qty: 7, profit: 15.5))
        #expect(open.confirmTitle == "确认做多 7 张，盈 15.5 美元平仓")
        #expect(open.request() == .open(BinanceOpenRequest(side: .long, qty: 7, tpUSD: "15.5")))
    }

    @Test("滑块一直没动：数量 1、金额 5.0 照发")
    func sendsTheDefaultsWhenNothingWasTouched() {
        #expect(form().request() == .open(BinanceOpenRequest(side: .long, qty: 1, tpUSD: "5.0")))
    }

    // MARK: 能不能下单

    @Test("一切正常时可以下单")
    func readyWhenAllIsWell() {
        #expect(form().isReady)
    }

    @Test("云服务不让下单：原因照摆，按钮停用；说的是自己这一边，不是另一边")
    func goesByTheServersWordForItsOwnSide() {
        let refused = BinanceActions(
            open: BinanceAction(allowed: false, reason: "币安数据已超过 10 秒没更新，请稍后再试"),
            add: BinanceAction(allowed: true), cancel: BinanceAction(allowed: false),
            tp: BinanceAction(allowed: false))
        let state = makeState(long: makeSide(actions: refused))
        let long = form(state)
        #expect(!long.isReady)
        #expect(long.verdict.reason == "币安数据已超过 10 秒没更新，请稍后再试")
        // 多头被挡不等于空头也被挡。
        #expect(form(state, side: .short).isReady)
    }

    @Test("没有行情不能下单（挂单价由云服务在下单那一刻读盘口决定，页面只需要知道有没有行情）")
    func needsAQuote() {
        let quoteless = form(makeState(market: nil))
        #expect(!quoteless.hasQuote)
        #expect(!quoteless.isReady)
    }

    @Test("有一件事在做时不能再下单，也不能改")
    func holdsStillWhileARequestIsOut() {
        for busy in [BinanceBusy.open, .add, .cancel, .tp, .close] {
            let waiting = form(busy: busy)
            #expect(!waiting.isIdle)
            #expect(!waiting.isReady)
        }
    }

    // MARK: 确认只针对屏幕上的那一单

    @Test("数量或金额任何一项变了确认的内容就不同：旧的「是」不能拿去确认新的订单")
    func theConfirmationIsForOneOrder() {
        let base = form().confirmKey
        #expect(form().confirmKey == base)
        #expect(form(draft: draft(qty: 3)).confirmKey != base)
        #expect(form(draft: draft(profit: 11)).confirmKey != base)
    }

    // MARK: 加仓

    @Test("有持仓时是加仓，按钮写明是哪一边")
    func addsToAPosition() {
        let add = form(holding())
        #expect(add.isAdding)
        #expect(add.startTitle == "多头加仓挂单")
        #expect(add.confirmTitle == "确认多头加仓 1 张")
        // 能不能加由云服务的 `add` 说了算，不是 `open`。
        #expect(add.verdict == BinanceAction(allowed: true))
    }

    @Test("另一边有持仓不会把这一边变成加仓")
    func aPositionOnTheOtherSideChangesNothing() {
        let short = form(holding(), side: .short)
        #expect(!short.isAdding)
        #expect(short.startTitle == "做空挂单")
    }

    @Test("加仓只发数量，不带止盈目标，云服务沿用原来的；草稿里的金额不影响它")
    func sendsNoTargetWhenAdding() {
        let add = form(holding(), draft: draft(qty: 2, profit: 20))
        #expect(add.confirmTitle == "确认多头加仓 2 张")
        #expect(add.request() == .add(BinanceAddRequest(side: .long, qty: 2, tpUSD: nil)))
    }

    @Test("空头持仓加仓的是空头")
    func addsToTheShort() {
        let add = form(holding(side: .short), side: .short)
        #expect(add.startTitle == "空头加仓挂单")
        #expect(add.confirmTitle == "确认空头加仓 1 张")
        #expect(add.request() == .add(BinanceAddRequest(side: .short, qty: 1, tpUSD: nil)))
    }

    // MARK: 网格

    @Test("金额按 0.5 一格收：从 0.5 到 1000 的每一格都不带浮点噪声")
    func snapsTheAmountWithoutNoise() {
        for step in 1...2000 {
            #expect(BinanceOrderForm.snapProfit(Double(step) * 0.5, max: 1000) == Double(step) / 2)
        }
        #expect(BinanceOrderForm.snapProfit(15.2, max: 50) == 15)
        #expect(BinanceOrderForm.snapProfit(15.3, max: 50) == 15.5)
        #expect(BinanceOrderForm.snapProfit(0, max: 50) == 0.5)
        #expect(BinanceOrderForm.snapProfit(1000, max: 50) == 50)
    }

    @Test("滑块给的数量收到 0.5 张的网格上、账户的上限里")
    func snapsTheQuantity() {
        let open = form(makeState(maxQty: 8.25))
        #expect(open.snapQty(0.04) == 0.5)
        #expect(open.snapQty(0.1 + 0.2) == 0.5)
        #expect(open.snapQty(0.8) == 1)
        #expect(open.snapQty(99) == 8)
    }

    @Test("常量与 Web 一致：默认 1 张、5 美元，金额一格 0.5、每张最远 10 美元")
    func constants() {
        #expect(BinanceOrderForm.defaultQty == 1)
        #expect(BinanceOrderForm.defaultProfit == 5)
        #expect(BinanceOrderForm.profitStep == 0.5)
        #expect(BinanceOrderForm.profitPerLot == 10)
    }
}
