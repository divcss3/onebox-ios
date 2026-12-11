import Foundation
import Testing

@testable import ToolBinance

/// 止盈价滑块的算术对齐 Web 的 `tp.ts`（与它的 `tp.test.ts` 同一批用例）：价格一律换成整数美分来算，
/// 因为 0.2 美元的步长在浮点数里累加会出噪声，而发给云服务的价格要是精确的十进制文本。
struct BinanceTakeProfitTests {
    private func range(_ side: BinanceSide, _ last: Double, _ entry: Double) throws -> BinanceTakeProfit.PriceRange {
        try #require(BinanceTakeProfit.range(side: side, last: last, entry: entry), "这个持仓应该有可选的止盈价")
    }

    @Test("多头：最近离现价 0.2、最远 10 美元，按 0.2 一格")
    func longRange() {
        // 614.10 + 0.2 = 614.30，向上取到 614.40；614.10 + 10 = 624.10，向下取到 624.00。
        #expect(
            BinanceTakeProfit.range(side: .long, last: 614.1, entry: 612.34)
                == BinanceTakeProfit.PriceRange(lo: 61440, hi: 62400))
    }

    @Test("空头：最近离现价 0.2、最远 10 美元，在现价之下")
    func shortRange() {
        // 614.10 - 0.2 = 613.90，向下取到 613.80；614.10 - 10 = 604.10，向上取到 604.20。
        #expect(
            BinanceTakeProfit.range(side: .short, last: 614.1, entry: 616)
                == BinanceTakeProfit.PriceRange(lo: 60420, hi: 61380))
    }

    @Test("正好离 0.2 的价格留着，不再往外推一格")
    func keepsAPriceExactlyTwoCentsAway() throws {
        #expect(try range(.long, 614.2, 612.34).lo == 61440)
        #expect(try range(.short, 614.2, 616).hi == 61400)
    }

    @Test("不管现价在哪一分钱上，都不会近于 0.2、也不会远于 10 美元")
    func neverCloserOrFurtherThanTheLimits() throws {
        for cents in 61000..<61100 {
            let last = Double(cents) / 100
            let long = try range(.long, last, 600)
            let short = try range(.short, last, 630)
            #expect(long.lo >= cents + 20)
            #expect(long.hi <= cents + 1000)
            #expect(short.hi <= cents - 20)
            #expect(short.lo >= cents - 1000)
        }
    }

    @Test("只给 0.2 的整数倍：现在选好的价格，下一个行情跳动之后还是同一个价格")
    func onlyOffersMultiplesOfTwoTenths() throws {
        for last in [614.1, 614.13, 614.19, 614.2, 700.01] {
            let long = try range(.long, last, 500)
            let short = try range(.short, last, 800)
            for edge in [long.lo, long.hi, short.lo, short.hi] {
                #expect(edge % 20 == 0)
            }
        }
    }

    @Test("多头亏着时从均价之上的第一格起：低于均价的止盈只会锁定亏损")
    func aLongUnderwaterStartsAboveTheAverage() {
        // 均价 612.34，现价 605.00：现价之上 0.2 的 605.20 比均价低，不能选；最低是均价之上的第一格 612.40。
        #expect(
            BinanceTakeProfit.range(side: .long, last: 605, entry: 612.34)
                == BinanceTakeProfit.PriceRange(lo: 61240, hi: 61500))
    }

    @Test("空头亏着时到均价之下的第一格为止")
    func aShortUnderwaterEndsBelowTheAverage() {
        // 均价 616.00，现价 622.00：现价之下 0.2 的 621.80 比均价高，不能选；最高是均价之下的第一格 615.80。
        #expect(
            BinanceTakeProfit.range(side: .short, last: 622, entry: 616)
                == BinanceTakeProfit.PriceRange(lo: 61200, hi: 61580))
    }

    @Test("均价正好在网格上时，要严格越过它")
    func goesStrictlyBeyondAnAverageOnTheGrid() {
        #expect(
            BinanceTakeProfit.range(side: .long, last: 605, entry: 612.4)
                == BinanceTakeProfit.PriceRange(lo: 61260, hi: 61500))
        #expect(
            BinanceTakeProfit.range(side: .short, last: 622, entry: 615.8)
                == BinanceTakeProfit.PriceRange(lo: 61200, hi: 61560))
    }

    @Test("均价离现价比滑块够得着的还远时没有可选的价格")
    func emptyWhenTheAverageIsOutOfReach() {
        #expect(BinanceTakeProfit.range(side: .long, last: 600, entry: 612.34) == nil)
        #expect(BinanceTakeProfit.range(side: .short, last: 630, entry: 616) == nil)
    }

    @Test("只剩一个价格可选时仍是范围，不是没有：两头重合在同一格上")
    func aSinglePriceIsStillARange() {
        // 均价 622.05：多头要严格高于它，第一格是 622.20；现价 612.34 往上最远也只到 622.20。
        let long = BinanceTakeProfit.range(side: .long, last: 612.34, entry: 622.05)
        #expect(long == BinanceTakeProfit.PriceRange(lo: 62220, hi: 62220))
        #expect(long?.isSingle == true)
        // 空头是镜像：均价 602.45，第一格是 602.40；现价 612.34 往下最远也只到 602.40。
        let short = BinanceTakeProfit.range(side: .short, last: 612.34, entry: 602.45)
        #expect(short == BinanceTakeProfit.PriceRange(lo: 60240, hi: 60240))
        #expect(short?.isSingle == true)
    }

    @Test("两端相同时只有一个价格：滑块没有可拖的范围")
    func aSinglePrice() {
        let single = BinanceTakeProfit.PriceRange(lo: 61440, hi: 61440)
        #expect(single.isSingle)
        #expect(!BinanceTakeProfit.PriceRange(lo: 61440, hi: 61460).isSingle)
    }

    // MARK: 在范围里挪动

    private let span = BinanceTakeProfit.PriceRange(lo: 61440, hi: 62400)

    @Test("按页面上显示的样子读价格，不按浮点数的样子")
    func readsAPriceAsShown() {
        // 0.29 * 100 在浮点数里是 28.999999999999996。
        #expect(BinanceTakeProfit.toCents(0.29) == 29)
        #expect(BinanceTakeProfit.toCents(614.1) == 61410)
    }

    @Test("不是有限的数、大得离谱的数当作没有价格，而不是让整数转换崩溃")
    func refusesNumbersThatAreNotPrices() {
        #expect(BinanceTakeProfit.toCents(.nan) == 0)
        #expect(BinanceTakeProfit.toCents(.infinity) == 0)
        #expect(BinanceTakeProfit.toCents(-.infinity) == 0)
        #expect(BinanceTakeProfit.toCents(1e300) == 0)
    }

    @Test("把价格收进范围")
    func clampsIntoTheRange() {
        #expect(span.clamp(61000) == 61440)
        #expect(span.clamp(62500) == 62400)
        #expect(span.clamp(61800) == 61800)
    }

    @Test("不在网格上的价格取最近的一格")
    func findsTheNearestStep() {
        #expect(BinanceTakeProfit.nearestStep(61609) == 61600)
        #expect(BinanceTakeProfit.nearestStep(61611) == 61620)
        #expect(BinanceTakeProfit.nearestStep(61620) == 61620)
    }

    @Test("美分写成云服务能精确解析的十进制文本")
    func writesCentsAsText() {
        #expect(BinanceTakeProfit.centsText(61880) == "618.80")
        #expect(BinanceTakeProfit.centsText(5) == "0.05")
        #expect(BinanceTakeProfit.centsText(100_000) == "1000.00")
        #expect(BinanceTakeProfit.centsText(60000) == "600.00")
    }

    @Test("步长与远近是 0.2、0.2、10 美元：和 Web 的 `STEP`、`NEAR`、`FAR` 一致")
    func constants() {
        #expect(BinanceTakeProfit.step == 0.2)
        #expect(BinanceTakeProfit.stepCents == 20)
        #expect(BinanceTakeProfit.nearCents == 20)
        #expect(BinanceTakeProfit.farCents == 1000)
    }
}
