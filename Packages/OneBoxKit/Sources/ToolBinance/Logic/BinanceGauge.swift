import Foundation

/// BinanceGauge 是持仓卡上的进度条读数。
public struct BinanceGauge: Sendable, Equatable {
    public let fraction: Double
    public let tone: BinanceTone
    public let text: String

    /// make 按 OneBox 算好的 `progress` 与浮动盈亏拼旁白：盈利红、亏损绿，亏损也按同一目标距离填充。
    public static func make(position: BinancePosition) -> BinanceGauge {
        let fraction = min(1, max(0, position.progress))
        let unrealized = position.unrealized
        if unrealized > 0, position.target > 0 {
            let text =
                "盈利 \(BinanceFormat.money(unrealized)) 美元，已到盈利进度目标的 \(Int((fraction * 100).rounded()))%"
            return BinanceGauge(fraction: fraction, tone: .rise, text: text)
        }
        if unrealized < 0 {
            var text = "亏损 \(BinanceFormat.money(abs(unrealized))) 美元"
            if position.target > 0 {
                text += "，已到目标距离的 \(Int((fraction * 100).rounded()))%"
            }
            return BinanceGauge(fraction: fraction, tone: .fall, text: text)
        }
        return BinanceGauge(fraction: 0, tone: .neutral, text: "暂无盈亏进度")
    }

    /// make 按后端算好的委托进度与颜色语义拼旁白：0 是没朝委托价移动，灰色空条。
    public static func make(order: BinanceOrder) -> BinanceGauge {
        let fraction = min(1, max(0, order.progress))
        let tone: BinanceTone
        switch order.progressTone {
        case .rise: tone = fraction > 0 ? .rise : .neutral
        case .fall: tone = fraction > 0 ? .fall : .neutral
        case .neutral: tone = .neutral
        }
        let percentage = Int((fraction * 100).rounded())
        let text = fraction > 0 ? "已到委托进度的 \(percentage)%" : "暂无委托进度"
        return BinanceGauge(fraction: fraction, tone: tone, text: text)
    }
}
