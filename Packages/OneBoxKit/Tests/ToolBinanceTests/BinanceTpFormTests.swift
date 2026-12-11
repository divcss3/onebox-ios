import Foundation
import Testing

@testable import ToolBinance

/// 「调整止盈价」此刻的样子对齐 Web 的 `TpAdjuster.vue`（与它的 `TpAdjuster.test.ts` 同一批用例）：
/// 滑块在现价上下 0.2 到 10 美元之间、0.2 一格；没拖过时站在止盈单现在的位置上，拖过的价格跟着现价平移的范围收进去；
/// 止盈单自己挪了就回到跟着它走。
struct BinanceTpFormTests {
    /// longPosition 是多头：均价 612.34，现价 614.10，止盈单挂在 616.09——滑块可选 614.40 到 624.00。
    private func longPosition(tp: BinanceProtect? = makeProtect(price: 616.09)) -> BinancePosition {
        makePosition(side: .long, entry: 612.34, tp: tp)
    }

    /// shortPosition 是空头：均价 616.00，现价 614.10，止盈单挂在 610.50——滑块可选 604.20 到 613.80。
    private func shortPosition(tp: BinanceProtect? = makeProtect(price: 610.5)) -> BinancePosition {
        makePosition(side: .short, entry: 616, tp: tp)
    }

    private func form(
        _ position: BinancePosition? = nil, last: Double? = 614.1,
        verdict: BinanceAction? = BinanceAction(allowed: true),
        busy: BinanceBusy? = nil, picked: Int? = nil
    ) -> BinanceTpForm {
        BinanceTpForm(
            position: position ?? longPosition(), last: last, verdict: verdict, busy: busy, picked: picked)
    }

    // MARK: 滑块

    @Test("多头：从现价之上到 10 美元之上，0.2 一格；两端的文字是带两位小数的价格")
    func theLongRange() {
        let adjusting = form()
        #expect(adjusting.range == BinanceTakeProfit.PriceRange(lo: 61440, hi: 62400))
        #expect(adjusting.loText == "614.40")
        #expect(adjusting.hiText == "624.00")
    }

    @Test("空头：从现价之下 10 美元到现价之下")
    func theShortRange() {
        let adjusting = form(shortPosition())
        #expect(adjusting.range == BinanceTakeProfit.PriceRange(lo: 60420, hi: 61380))
    }

    @Test("没拖过：站在离止盈单最近的一格，读数写它真实的价格")
    func standsNearTheOrder() {
        let adjusting = form()
        #expect(adjusting.at == 61600)
        #expect(!adjusting.hasPicked)
        #expect(adjusting.currentText == "当前 616.09")
    }

    @Test("止盈单还没有价格：站在近的一头，读数写破折号")
    func standsAtTheNearEndWithoutAPrice() {
        let adjusting = form(longPosition(tp: makeProtect(price: 0, status: "missing")))
        #expect(adjusting.at == 61440)
        #expect(adjusting.currentText == "当前 —")
    }

    @Test("止盈单在够不着的地方：滑块停在最远处，读数仍是它真实的价格")
    func standsAtTheFarEndForAnOrderOutOfReach() {
        let adjusting = form(longPosition(tp: makeProtect(price: 650)))
        #expect(adjusting.at == 62400)
        #expect(adjusting.currentText == "当前 650.00")
    }

    @Test("止盈单是 nil（旧数据没有这一项）：当作没有价格")
    func noOrderAtAll() {
        let adjusting = form(longPosition(tp: nil))
        #expect(adjusting.at == 61440)
        #expect(adjusting.placed == 0)
        #expect(adjusting.notice == nil)
    }

    // MARK: 提醒

    @Test("正常挂着的止盈单不提醒：它的价格已经在读数里")
    func workingOrdersAreNotRepeated() {
        #expect(form().notice == nil)
    }

    @Test("缺失是黄色的提醒，失败是红色的")
    func missingAndFailedOrdersAreWarned() throws {
        let missing = try #require(form(longPosition(tp: makeProtect(price: 0, status: "missing"))).notice)
        #expect(missing.text.contains("还没挂上"))
        #expect(!missing.isFailure)

        let failed = try #require(
            form(longPosition(tp: makeProtect(price: 616.09, status: "failed", error: "币安拒绝了"))).notice)
        #expect(failed.text.contains("挂单失败：币安拒绝了"))
        #expect(failed.isFailure)
    }

    // MARK: 拖价格

    @Test("没拖过：没有东西可改，按钮写「改止盈价」")
    func nothingToApplyUntilMoved() {
        let idle = form()
        #expect(idle.applyTitle == "改止盈价")
        #expect(!idle.isReady)
        #expect(idle.request() == nil)
    }

    @Test("多头拖到 618.80：读数写高于现价多少，按钮写明改为多少，请求带这一边与精确的价格文本")
    func pickingForALong() {
        let picked = form(picked: 61880)
        #expect(picked.hasPicked)
        #expect(picked.pickedPrice == "618.80")
        #expect(picked.gapText == "高于现价 4.70")
        #expect(picked.applyTitle == "改止盈价为 618.80")
        #expect(picked.isReady)
        #expect(picked.request() == BinanceTpRequest(side: .long, tpPrice: "618.80"))
    }

    @Test("空头拖到 608.40：低于现价 5.70；整数价格也写两位小数，空头发空头")
    func pickingForAShort() {
        let picked = form(shortPosition(), picked: 60840)
        #expect(picked.gapText == "低于现价 5.70")
        let whole = form(shortPosition(), picked: 61000)
        #expect(whole.request() == BinanceTpRequest(side: .short, tpPrice: "610.00"))
    }

    @Test("拖到止盈单已经在的价格：没有东西可改")
    func pickingThePlacedPriceChangesNothing() {
        let adjusting = form(longPosition(tp: makeProtect(price: 616.2)), picked: 61620)
        #expect(!adjusting.isChanged)
        #expect(!adjusting.isReady)
    }

    @Test("现价跳了一下：范围跟着平移，选好的价格不动、距离重新算")
    func theRangeFollowsTheLastPrice() {
        let moved = form(last: 614.5, picked: 61880)
        #expect(moved.at == 61880)
        #expect(moved.range == BinanceTakeProfit.PriceRange(lo: 61480, hi: 62440))
        #expect(moved.gapText == "高于现价 4.30")
        #expect(moved.applyTitle == "改止盈价为 618.80")
    }

    @Test("现价追上了选好的价格：只能停在范围的边上")
    func thePriceIsPulledIntoTheRange() {
        let caught = form(last: 620, picked: 61440)
        #expect(caught.range?.lo == 62020)
        #expect(caught.at == 62020)
        #expect(caught.applyTitle == "改止盈价为 620.20")
    }

    @Test("止盈单自己挪了：选过的价格已经过时（由页面清掉），读数写它现在的价格")
    func theOrderMovedItself() {
        let moved = form(longPosition(tp: makeProtect(price: 618.8)))
        #expect(moved.placed == 61880)
        #expect(moved.currentText == "当前 618.80")
        #expect(!moved.isReady)
    }

    // MARK: 不能用的时候

    @Test("有一件事在做时：不能改，请求发不出去；任何一种操作都算")
    func holdsStillWhileARequestIsOut() {
        for busy in [BinanceBusy.tp, .open] {
            let waiting = form(busy: busy, picked: 61880)
            #expect(!waiting.isIdle)
            #expect(!waiting.isReady)
            #expect(waiting.request() == nil)
        }
    }

    @Test("云服务不让改：原因照摆，不能改")
    func refusedByTheServer() {
        let refused = form(
            verdict: BinanceAction(allowed: false, reason: "加仓单还没成交完：止盈单要等持仓定了才能改"), picked: 61880)
        #expect(refused.reason == "加仓单还没成交完：止盈单要等持仓定了才能改")
        #expect(!refused.isAllowed)
        #expect(!refused.isReady)
        #expect(refused.request() == nil)
    }

    @Test("允许的时候没有原因：云服务多带了一句话也不摆出来")
    func noReasonWhenAllowed() {
        #expect(form().reason == nil)
        #expect(form(verdict: BinanceAction(allowed: true, reason: "多余的话")).reason == nil)
    }

    @Test("云服务不回这一项（比页面旧）：只说明原因，不摆滑块")
    func anOlderCloudService() {
        let outdated = form(verdict: nil)
        #expect(outdated.mode == .outdated)
        #expect(outdated.range == nil)
    }

    @Test("还没有行情：只说明原因")
    func noQuote() {
        #expect(form(last: nil).mode == .noQuote)
        // 没有现价就没有范围，滑块也不站在任何位置上；空头在现价 0 时按数学上算仍有一段，所以两个方向都要看。
        for position in [longPosition(), shortPosition()] {
            let quoteless = form(position, last: nil, picked: 61880)
            #expect(quoteless.range == nil)
            #expect(quoteless.at == 0)
            #expect(!quoteless.isReady)
        }
    }

    @Test("持仓亏得比滑块够得着的还多：没有可选的价格")
    func nothingToPick() {
        let hopeless = form(last: 600)
        #expect(hopeless.mode == .noRange)
        #expect(hopeless.range == nil)
        #expect(hopeless.at == 0)
    }

    @Test("能调整时摆滑块")
    func adjustingMode() {
        #expect(form().mode == .adjusting(BinanceTakeProfit.PriceRange(lo: 61440, hi: 62400)))
    }
}
