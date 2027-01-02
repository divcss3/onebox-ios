import Foundation
import OneBoxCore

/// BinanceKlineCardSide 是十字线详情卡片贴的边：竖虚线在右半边贴左，否则贴右。
enum BinanceKlineCardSide: Equatable {
    case left
    case right

    static func forCrosshair(x: Double, plotWidth: Double) -> BinanceKlineCardSide {
        guard x.isFinite, plotWidth.isFinite, plotWidth > 0 else { return .right }
        return x > plotWidth / 2 ? .left : .right
    }
}

/// BinanceKlineCard 是十字线点中一根蜡烛时卡片上的读数，字段与币安 App 的 K 线详情一致。
/// 只算数与格式化，不碰界面；卡片怎么摆、何时显示由 `BinanceKlineOverlay` 决定。
struct BinanceKlineCard: Equatable {
    let time: String
    let open: String
    let high: String
    let low: String
    let close: String
    let change: String
    let changePercent: String
    let amplitude: String
    let volume: String
    let quoteVolume: String
    let tone: BinanceTone

    init?(
        candle: BinanceCandle, interval: BinanceKlineInterval, priceDecimals: Int = 2, qtyDecimals: Int = 2
    ) {
        guard candle.open.isFinite, candle.open > 0 else { return nil }
        let priceDigits = max(0, min(8, priceDecimals))
        let qtyDigits = max(0, min(8, qtyDecimals))
        let change = candle.close - candle.open
        let changeRatio = change / candle.open
        let amplitudeRatio = (candle.high - candle.low) / candle.open
        let body = BinanceFormat.price(abs(change), decimals: priceDigits)
        let zero = body.allSatisfy { $0 == "0" || $0 == "." }
        self.tone = zero ? .neutral : (change > 0 ? .rise : .fall)
        self.time = BinanceKlineFormat.barTime(candle.openTime, interval: interval)
        self.open = BinanceFormat.price(candle.open, decimals: priceDigits)
        self.high = BinanceFormat.price(candle.high, decimals: priceDigits)
        self.low = BinanceFormat.price(candle.low, decimals: priceDigits)
        self.close = BinanceFormat.price(candle.close, decimals: priceDigits)
        self.change = Self.signedPrice(change, decimals: priceDigits)
        self.changePercent = changeRatio.isFinite ? BinanceFormat.changePct(changeRatio * 100) : Format.noFigure
        self.amplitude = amplitudeRatio.isFinite ? BinanceFormat.percent(amplitudeRatio) : Format.noFigure
        self.volume = Format.grouped(candle.volume, minFraction: 2, maxFraction: max(2, qtyDigits))
        self.quoteVolume = Self.quoteVolumeText(candle.quoteVolume)
    }

    /// signedPrice 给涨跌带符号，0 不带符号，格式与价格一致。
    static func signedPrice(_ value: Double, decimals: Int) -> String {
        guard value.isFinite else { return Format.noFigure }
        let body = BinanceFormat.price(abs(value), decimals: decimals)
        if body.allSatisfy({ $0 == "0" || $0 == "." }) { return body }
        return (value > 0 ? "+" : "-") + body
    }

    /// quoteVolumeText 把成交额写成币安 App 的中文单位：不足一万用千分位，一万起用「万」，一亿起用「亿」。
    static func quoteVolumeText(_ value: Double) -> String {
        guard value.isFinite else { return Format.noFigure }
        let sign = value < 0 ? "-" : ""
        let magnitude = abs(value)
        let scaled: Double
        let unit: String
        if magnitude >= 1e8 {
            scaled = magnitude / 1e8
            unit = "亿"
        } else if magnitude >= 1e4 {
            scaled = magnitude / 1e4
            unit = "万"
        } else {
            scaled = magnitude
            unit = ""
        }
        return sign + Format.grouped(scaled, minFraction: 2, maxFraction: 2) + unit
    }
}
