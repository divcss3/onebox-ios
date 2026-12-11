import Testing

@testable import ToolBinance

/// 图上看的那一段：一屏 60 根、右边留 3 格（Web 的 `VISIBLE_BARS`、`RIGHT_BARS`），往回翻时 K 线只平移、宽度不变，
/// 新读到的 K 线不会把翻到一半的图推走。
@Suite
struct BinanceKlineWindowTests {
    @Test("一屏的根数与右边留的格数与 Web 一致")
    func constants() {
        #expect(BinanceKlineWindow.visibleBars == 60)
        #expect(BinanceKlineWindow.rightPadSlots == 3)
    }

    @Test("一根都没有：没有格子，也没有范围，翻不动")
    func empty() {
        let window = BinanceKlineWindow(total: 0, offset: 5)
        #expect(window.slots == 0)
        #expect(window.range == 0..<0)
        #expect(window.offset == 0)
        #expect(BinanceKlineWindow(total: -3, offset: 0).total == 0)
    }

    @Test("不足一屏：全部画出来，右边仍留 3 格，翻不动")
    func shorterThanOneScreen() {
        let window = BinanceKlineWindow(total: 10, offset: 4)
        #expect(window.slots == 13)
        #expect(window.offset == 0)
        #expect(window.range == 0..<10)
        #expect(BinanceKlineWindow.maxOffset(total: 10) == 0)
        #expect(BinanceKlineWindow.maxOffset(total: 60) == 0)
        #expect(BinanceKlineWindow.maxOffset(total: 61) == 1)
    }

    @Test("贴着最新：最近 60 根铺满，后面 3 格是空的")
    func latest() {
        let window = BinanceKlineWindow(total: 140, offset: 0)
        #expect(window.slots == 63)
        #expect(window.range == 80..<140)
    }

    @Test("往回翻 3 根后右边的空格被填满，再往回翻是整屏平移：格数不变，每根的宽度不变")
    func panning() {
        let three = BinanceKlineWindow(total: 140, offset: 3)
        #expect(three.range == 77..<140)
        #expect(three.range.count == three.slots)
        let ten = BinanceKlineWindow(total: 140, offset: 10)
        #expect(ten.offset == 10)
        #expect(ten.range == 70..<133)
        #expect(ten.range.count == ten.slots)
    }

    @Test("翻到最早的一根贴着左边就翻不动了；往最新翻过头停在最新")
    func panIsClamped() {
        #expect(BinanceKlineWindow.maxOffset(total: 140) == 80)
        let oldest = BinanceKlineWindow(total: 140, offset: 1000)
        #expect(oldest.offset == 80)
        #expect(oldest.range == 0..<63)
        #expect(BinanceKlineWindow(total: 140, offset: -4).offset == 0)
    }

    @Test("只比一屏多一点：翻到头时右边还有一格空")
    func justOverOneScreen() {
        let window = BinanceKlineWindow(total: 62, offset: 2)
        #expect(window.range == 0..<62)
        #expect(window.slots == 63)
    }

    // MARK: 新数据来了以后

    @Test("贴着最新的继续贴着最新；新来几根都一样")
    func latestStaysLatest() {
        let old = candles(0, 99)
        let next = candles(0, 103)
        #expect(BinanceKlineWindow.anchoredOffset(0, from: old, to: next) == 0)
    }

    @Test("往回翻着看：右边缘那一根仍在右边缘，新来的几根只让位置的数字变大")
    func anchoredWhileLookingBack() {
        let old = candles(0, 99)
        let next = candles(0, 104)
        // 原来右边缘是第 89 根（离最新 10 根）；新数据里它离最新 15 根。
        #expect(BinanceKlineWindow.anchoredOffset(10, from: old, to: next) == 15)
    }

    @Test("右边缘那一根不在新数据里（整段重读）：保持原来的数，再收进范围")
    func anchorGone() {
        let old = candles(0, 99)
        let reread = candles(500, 560)
        // 61 根最多翻 1 根。
        #expect(BinanceKlineWindow.anchoredOffset(10, from: old, to: reread) == 1)
        #expect(BinanceKlineWindow.anchoredOffset(1, from: old, to: reread) == 1)
    }

    @Test("原来的数据不够长、对不上右边缘：也只是收进范围，不崩")
    func anchorOutOfRange() {
        let old = candles(0, 4)
        let next = candles(0, 99)
        #expect(BinanceKlineWindow.anchoredOffset(30, from: old, to: next) == 30)
        #expect(BinanceKlineWindow.anchoredOffset(500, from: old, to: next) == 40)
        #expect(BinanceKlineWindow.anchoredOffset(-3, from: old, to: next) == 0)
    }

    @Test("新数据变短了：位置收进能翻到的范围")
    func shrinks() {
        let old = candles(0, 139)
        let next = candles(100, 139)
        #expect(BinanceKlineWindow.anchoredOffset(30, from: old, to: next) == 0)
    }
}
