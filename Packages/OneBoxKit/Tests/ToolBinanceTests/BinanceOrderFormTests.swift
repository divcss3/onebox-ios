import Foundation
import Testing

@testable import ToolBinance

/// 下单表单此刻的样子对齐 Web 的 `OrderForm.vue`（与它的 `OrderForm.test.ts` 同一批用例）：
/// 数量 0.5 张起、一格 0.5 张，两项都收在账户允许的范围里；空仓是开仓、有持仓是加仓；
/// 加仓只有数量一根滑块，请求里不带 `tp_usd`。
struct BinanceOrderFormTests {
    private func form(
        _ state: BinanceState = makeState(), side: BinanceSide = .long, busy: BinanceBusy? = nil,
        draft: BinanceOrderDraft = BinanceOrderDraft()
    ) -> BinanceOrderForm {
        BinanceOrderForm(state: state, side: side, busy: busy, draft: draft)
    }

    private func holding(qty: Double = 4, target: Double = 15, side: BinanceSide = .long) -> BinanceState {
        let held = makeSide(position: makePosition(side: side, qty: qty, tpUSD: target), actions: holdingActions)
        return makeState(long: side == .long ? held : makeSide(), short: side == .short ? held : makeSide())
    }

    private func draft(qty: Double = 1, limitPrice: String = "") -> BinanceOrderDraft {
        BinanceOrderDraft(qty: qty, limitPrice: limitPrice)
    }

    // MARK: 开仓

    @Test("数量从 0.5 张到账户开得了的数，向下收到 0.5 的网格；说明里写着最多几个")
    func offersAQuantityUpToTheLimit() {
        let open = form(makeState(maxQty: 8.25))
        #expect(open.maxQty == 8)
        #expect(open.quantityTail.contains("最多 8"))
        #expect(!open.quantityTail.contains("QQQ"))
        #expect(form(makeState(maxQty: 8.5)).maxQty == 8.5)
    }

    @Test("默认数量 1 张；开仓不带止盈滑块，tp_usd 按每张 8 美元算")
    func startsAtOneLotWithDefaultTakeProfit() {
        let open = form()
        #expect(open.qty == 1)
        #expect(!open.isAdding)
        #expect(BinanceOrderForm.openTpUSD(qty: 1) == "8.0")
    }

    @Test("开仓 tp_usd 用十分位整数算，固定一位小数，并通过云服务 parseTP 形状")
    func openTakeProfitText() throws {
        let pattern = try Regex(BinanceOrderForm.parseTPPattern)
        for (qty, want) in [
            (0.1, "0.8"), (0.5, "4.0"), (1.0, "8.0"), (1.2, "9.6"), (1.5, "12.0"), (18.5, "148.0"),
        ] as [(Double, String)] {
            let text = BinanceOrderForm.openTpUSD(qty: qty)
            #expect(text == want, "\(qty)")
            #expect(try pattern.wholeMatch(in: text) != nil, "\(text)")
        }
    }

    @Test("账户能开的数量变少了，数量收回到新的上限；上限之内的不动")
    func pullsTheQuantityBack() {
        var typed = draft(qty: 8)
        let state = makeState(maxQty: 5)
        let fitted = form(state, draft: typed)
        #expect(fitted.qty == 5)
        typed.fit(maxQty: fitted.maxQty)
        #expect(typed.qty == 5)

        var inside = draft(qty: 2)
        inside.fit(maxQty: 5)
        #expect(inside == draft(qty: 2))
    }

    @Test("连最小的一档（0.5 张）也开不了时：滑块收在下限，说明里写最多 0，没法下单")
    func noRoomForEvenTheSmallestStep() {
        for maxQty in [0, 0.4] {
            let none = form(makeState(maxQty: maxQty))
            #expect(!none.hasRoom, "\(maxQty)")
            #expect(none.maxQty == BinanceQuantity.minimum)
            #expect(none.quantityTail == " 个，最多 0")
            #expect(!none.isReady)
        }
    }

    @Test("账户正好还能开 0.5 张：有余量，数量收到最小，仍能下单")
    func exactlyOneStepLeft() {
        let last = form(makeState(maxQty: 0.5))
        #expect(last.hasRoom)
        #expect(last.maxQty == 0.5)
        #expect(last.qty == 0.5)
        #expect(last.quantityTail == " 个，最多 0.5")
        #expect(last.confirmTitle == "确认做多")
        #expect(last.isReady)
    }

    @Test("空头的表单只开空头")
    func theShortForm() {
        let short = form(side: .short, draft: draft(qty: 2))
        #expect(short.startTitle == "做空挂单")
        #expect(short.confirmTitle == "确认做空")
        #expect(short.request() == .open(BinanceOpenRequest(side: .short, qty: 2, tpUSD: "16.0")))
    }

    @Test("按钮上的字：第一步是挂单，第二步只写确认动作")
    func titles() {
        let open = form()
        #expect(open.startTitle == "做多挂单")
        #expect(open.confirmTitle == "确认做多")
    }

    @Test("发出去的就是屏幕上的数量与默认 tp_usd")
    func requestsWhatWasOnTheScreen() {
        let open = form(draft: draft(qty: 7))
        #expect(open.confirmTitle == "确认做多")
        #expect(open.request() == .open(BinanceOpenRequest(side: .long, qty: 7, tpUSD: "56.0")))
    }

    @Test("滑块一直没动：数量 1、tp_usd 8.0 照发")
    func sendsTheDefaultsWhenNothingWasTouched() {
        #expect(form().request() == .open(BinanceOpenRequest(side: .long, qty: 1, tpUSD: "8.0")))
    }

    @Test("挂单价格原样出现在请求里")
    func sendsLimitPriceWhenSet() {
        let priced = form(draft: draft(limitPrice: "604.40"))
        #expect(priced.request() == .open(BinanceOpenRequest(side: .long, qty: 1, tpUSD: "8.0", price: "604.40")))
        #expect(
            form(draft: draft(limitPrice: "  ")).request()
                == .open(BinanceOpenRequest(side: .long, qty: 1, tpUSD: "8.0")))
    }

    // MARK: 能不能下单

    @Test("一切正常时可以下单")
    func readyWhenAllIsWell() {
        #expect(form().isReady)
    }

    @Test("挂单价格格式不对不能下单")
    func rejectsBadLimitPrice() {
        let bad = form(draft: draft(limitPrice: "abc"))
        #expect(bad.priceError != nil)
        #expect(!bad.isReady)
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

    @Test("数量或挂单价格任何一项变了确认的内容就不同：旧的「是」不能拿去确认新的订单")
    func theConfirmationIsForOneOrder() {
        let base = form().confirmKey
        #expect(form().confirmKey == base)
        #expect(form(draft: draft(qty: 3)).confirmKey != base)
        #expect(form(draft: draft(limitPrice: "600")).confirmKey != base)
    }

    // MARK: 加仓

    @Test("有持仓时是加仓，按钮写明是哪一边")
    func addsToAPosition() {
        let add = form(holding())
        #expect(add.isAdding)
        #expect(add.startTitle == "多头加仓挂单")
        #expect(add.confirmTitle == "确认多头加仓")
        #expect(add.verdict == BinanceAction(allowed: true))
    }

    @Test("另一边有持仓不会把这一边变成加仓")
    func aPositionOnTheOtherSideChangesNothing() {
        let short = form(holding(), side: .short)
        #expect(!short.isAdding)
        #expect(short.startTitle == "做空挂单")
    }

    @Test("加仓只发数量，不带止盈目标，云服务沿用原来的")
    func sendsNoTargetWhenAdding() {
        let add = form(holding(), draft: draft(qty: 2, limitPrice: "610"))
        #expect(add.confirmTitle == "确认多头加仓")
        #expect(add.request() == .add(BinanceAddRequest(side: .long, qty: 2, price: "610")))
    }

    @Test("空头持仓加仓的是空头")
    func addsToTheShort() {
        let add = form(holding(side: .short), side: .short)
        #expect(add.startTitle == "空头加仓挂单")
        #expect(add.confirmTitle == "确认空头加仓")
        #expect(add.request() == .add(BinanceAddRequest(side: .short, qty: 1, tpUSD: nil)))
    }

    // MARK: 网格

    @Test("滑块给的数量收到 0.5 张的网格上、账户的上限里")
    func snapsTheQuantity() {
        let open = form(makeState(maxQty: 8.25))
        #expect(open.snapQty(0.04) == 0.5)
        #expect(open.snapQty(0.1 + 0.2) == 0.5)
        #expect(open.snapQty(0.8) == 1)
        #expect(open.snapQty(99) == 8)
    }

    @Test("常量与 Web 一致：默认 1 张，开仓每张 8 美元止盈偏移")
    func constants() {
        #expect(BinanceOrderForm.defaultQty == 1)
        #expect(BinanceOrderForm.openTpUsdPerLot == 8)
    }
}
