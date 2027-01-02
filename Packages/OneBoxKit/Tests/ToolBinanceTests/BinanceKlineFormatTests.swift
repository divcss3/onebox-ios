import Testing

@testable import ToolBinance

/// K 线图上时间与读数的写法，与 Web 的 `klineOptions.ts` 一致。时间一律写北京时间，与这台设备在哪个时区无关。
@Suite
struct BinanceKlineFormatTests {
    /// 2026-12-08 北京时间 18:30、16:00、00:00 开盘的几根（毫秒）。
    private let evening: Int64 = 1_796_725_800_000
    private let afternoon: Int64 = 1_796_716_800_000
    private let midnight: Int64 = 1_796_659_200_000

    @Test("读数里的时间：日线写日期，其余写月日与时分")
    func barTime() {
        #expect(BinanceKlineFormat.barTime(evening, interval: .minutes15) == "12-08 18:30")
        #expect(BinanceKlineFormat.barTime(evening, interval: .minutes3) == "12-08 18:30")
        #expect(BinanceKlineFormat.barTime(afternoon, interval: .hours4) == "12-08 16:00")
        #expect(BinanceKlineFormat.barTime(midnight, interval: .day1) == "2026-12-08")
    }

    @Test("午夜写 00:00，不写成 24:00；日期是北京时间的这一天，不是 UTC 的")
    func midnightIsZero() {
        #expect(BinanceKlineFormat.barTime(midnight, interval: .hours4) == "12-08 00:00")
        #expect(BinanceKlineFormat.axisLabel(midnight, interval: .minutes15) == "00:00")
        // UTC 里这一刻还是前一天的 16:00。
        #expect(BinanceKlineFormat.barTime(midnight, interval: .day1) == "2026-12-08")
    }

    @Test("横轴的字：三分与十五分只写时刻，四小时带日期，日线只写月日")
    func axisLabel() {
        #expect(BinanceKlineFormat.axisLabel(evening, interval: .minutes3) == "18:30")
        #expect(BinanceKlineFormat.axisLabel(evening, interval: .minutes5) == "18:30")
        #expect(BinanceKlineFormat.axisLabel(evening, interval: .minutes15) == "18:30")
        #expect(BinanceKlineFormat.axisLabel(evening, interval: .hours4) == "12-08 18:30")
        #expect(BinanceKlineFormat.axisLabel(evening, interval: .day1) == "12-08")
    }

    @Test("年份写四位，月日时分补零")
    func zeroPadding() {
        // 2027-01-02 北京时间 03:04。
        let early: Int64 = 1_798_830_240_000
        #expect(BinanceKlineFormat.barTime(early, interval: .minutes3) == "01-02 03:04")
        #expect(BinanceKlineFormat.barTime(early, interval: .day1) == "2027-01-02")
        #expect(BinanceKlineFormat.axisLabel(early, interval: .day1) == "01-02")
    }

    @Test("读数的第一行：时间与开高低收，价格两位小数")
    func bar() {
        let sample = BinanceCandle(
            openTime: evening, open: 612.03, high: 612.6, low: 611.92, close: 612.34, volume: 216.6,
            quoteVolume: 132_000)
        #expect(
            BinanceKlineFormat.bar(sample, interval: .minutes15)
                == "12-08 18:30 · 开 612.03 · 高 612.60 · 低 611.92 · 收 612.34")
        #expect(
            BinanceKlineFormat.bar(sample, interval: .day1)
                == "2026-12-08 · 开 612.03 · 高 612.60 · 低 611.92 · 收 612.34")
    }

    @Test("纵轴与水平线的价格：去掉末尾无信息的 0，真实小数保留")
    func axisPrice() {
        #expect(BinanceKlineFormat.axisPrice(680) == "680")
        #expect(BinanceKlineFormat.axisPrice(680.5) == "680.5")
        #expect(BinanceKlineFormat.axisPrice(675.36) == "675.36")
        #expect(BinanceKlineFormat.axisPrice(0) == "0")
        #expect(BinanceKlineFormat.axisPrice(.nan) == "—")
    }
}
