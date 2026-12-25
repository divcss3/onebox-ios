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

    public static func positionBadge(_ side: BinanceSide) -> String {
        side == .long ? BinanceMessages.longBadge : BinanceMessages.shortBadge
    }

    public static func orderQtyText(qty: Double, filled: Double, decimals: Int) -> String {
        if filled > 0, filled < qty {
            return "\(BinanceFormat.qty(filled, decimals: decimals))/\(BinanceFormat.qty(qty, decimals: decimals))"
        }
        return BinanceFormat.qty(qty, decimals: decimals)
    }
}
