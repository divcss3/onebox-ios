import Foundation
import OneBoxCore

/// BinanceKlineFormat 是 K 线图上时间与读数的写法。时间一律写北京时间：币安的 K 线按北京时间切日，
/// 页面又是给在国内的人看的，所以不管这台设备在哪个时区都一样（Web 的 `klineOptions.ts` 同理）。
enum BinanceKlineFormat {
    private static let beijing: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }()

    private static func parts(_ openTime: Int64) -> DateComponents {
        beijing.dateComponents(
            [.year, .month, .day, .hour, .minute], from: Date(timeIntervalSince1970: Double(openTime) / 1000))
    }

    /// barTime 是读数里那根 K 线的时间：日线只写日期「2026-12-08」，其余写「12-08 18:30」。
    /// 小时用 0 到 23，午夜是 `00:00`，不会写成 `24:00`。
    static func barTime(_ openTime: Int64, interval: BinanceKlineInterval) -> String {
        let p = parts(openTime)
        if interval == .day1 {
            return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
        }
        return String(format: "%02d-%02d %02d:%02d", p.month ?? 0, p.day ?? 0, p.hour ?? 0, p.minute ?? 0)
    }

    /// axisLabel 是横轴刻度上的字：三分钟与十五分钟的一屏不到一天，只写时刻「18:30」；四小时的一屏有十天，要带日期；
    /// 日线只写「12-08」。
    static func axisLabel(_ openTime: Int64, interval: BinanceKlineInterval) -> String {
        let p = parts(openTime)
        switch interval {
        case .minutes3, .minutes5, .minutes15:
            return String(format: "%02d:%02d", p.hour ?? 0, p.minute ?? 0)
        case .hours4:
            return String(format: "%02d-%02d %02d:%02d", p.month ?? 0, p.day ?? 0, p.hour ?? 0, p.minute ?? 0)
        case .day1:
            return String(format: "%02d-%02d", p.month ?? 0, p.day ?? 0)
        }
    }

    /// bar 是读数的第一行：「12-08 18:30 · 开 612.03 · 高 612.60 · 低 611.92 · 收 612.34」，写法与 Web 一致。
    static func bar(_ candle: BinanceCandle, interval: BinanceKlineInterval, priceDecimals: Int = 2) -> String {
        let time = barTime(candle.openTime, interval: interval)
        let d = priceDecimals
        let open = BinanceFormat.price(candle.open, decimals: d)
        let high = BinanceFormat.price(candle.high, decimals: d)
        let low = BinanceFormat.price(candle.low, decimals: d)
        let close = BinanceFormat.price(candle.close, decimals: d)
        return "\(time) · 开 \(open) · 高 \(high) · 低 \(low) · 收 \(close)"
    }

    /// axisPrice 是纵轴与水平十字线的价格：最多 `priceDecimals` 位小数，去掉末尾没有信息的 0（680.00 写成 680，675.36 保留）。
    static func axisPrice(_ value: Double, decimals: Int = 2) -> String {
        guard value.isFinite else { return Format.noFigure }
        var text = BinanceFormat.price(value, decimals: decimals)
        guard text.contains(".") else { return text }
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// countdown 是当前蜡烛收盘还剩多久：从开盘时刻加一个周期长度算起，过期收到 00:00:00。
    static func countdown(openTime: Int64, interval: BinanceKlineInterval, nowMs: Int64) -> String {
        let end = openTime + BinanceLivePrice.span(of: interval)
        return BinanceFormat.countdown(remainingMs: Double(max(0, end - nowMs)))
    }
}
