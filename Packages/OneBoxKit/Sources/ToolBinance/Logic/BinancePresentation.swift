import Foundation
import OneBoxCore

/// BinancePairQuote 是交易对卡片上的价与涨跌。
public struct BinancePairQuote: Sendable, Equatable {
    public let priceText: String
    public let changeText: String
    public let tone: BinanceTone
    public let offsetText: String
}

public enum BinancePresentation {
    public static func pairQuote(_ pair: BinancePair) -> BinancePairQuote {
        let priceText =
            pair.last.map { BinanceFormat.price($0, decimals: pair.priceDecimals) } ?? Format.noFigure
        let change = pair.changePct
        let tone: BinanceTone =
            change.map { $0 > 0 ? .rise : ($0 < 0 ? .fall : .neutral) } ?? .neutral
        let changeText = BinanceFormat.changePct(change)
        let offsetText = BinanceFormat.price(pair.offset, decimals: pair.priceDecimals)
        return BinancePairQuote(priceText: priceText, changeText: changeText, tone: tone, offsetText: offsetText)
    }

    public static func positionTitle(_ side: BinanceSide) -> String {
        side == .long ? BinanceMessages.longPosition : BinanceMessages.shortPosition
    }

    public static func orderTime(_ millis: Int64) -> String {
        let ms = Double(millis)
        let seconds = ms / 1000
        let date = Date(timeIntervalSince1970: seconds)
        let calendar = Calendar(identifier: .gregorian)
        var beijing = calendar
        beijing.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        let today = beijing.startOfDay(for: Date())
        let day = beijing.startOfDay(for: date)
        let time = DateFormatter()
        time.locale = Locale(identifier: "zh_CN")
        time.timeZone = beijing.timeZone
        if day == today {
            time.dateFormat = "HH:mm:ss"
        } else {
            time.dateFormat = "MM-dd HH:mm:ss"
        }
        return time.string(from: date)
    }

    public static func orderQtyText(qty: Double, filled: Double, decimals: Int) -> String {
        if filled > 0, filled < qty {
            return "\(BinanceFormat.qty(filled, decimals: decimals))/\(BinanceFormat.qty(qty, decimals: decimals))"
        }
        return BinanceFormat.qty(qty, decimals: decimals)
    }
}
