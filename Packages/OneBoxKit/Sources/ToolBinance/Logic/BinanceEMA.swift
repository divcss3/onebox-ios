import Foundation

/// BinanceEMALine 是图上画的三条指数移动平均线，由快到慢。5 与 30 是金叉死叉用的两条，画粗；15 只是参照，画细。
/// 图例的色块和它的线一样粗。线宽可以是小数：画出来会抗锯齿，0.75 看上去就是比 1 淡而细的线。
public enum BinanceEMALine: CaseIterable, Sendable {
    case fast
    case mid
    case slow

    /// period 是平均的根数。与后端 `cross.go` 判断金叉死叉用的 5 与 30 一致。
    public var period: Int {
        switch self {
        case .fast: 5
        case .mid: 15
        case .slow: 30
        }
    }

    /// width 是线宽（点）。
    public var width: Double {
        switch self {
        case .fast, .slow: 1.5
        case .mid: 0.75
        }
    }

    /// name 是图例与读数里的写法：「EMA(5)」。
    public var name: String { "EMA(\(period))" }
}

/// BinanceEMA 算指数移动平均：前 `period` 根的简单平均当第一个值，之后每根 `ema = 收盘 × k + 前值 × (1 - k)`，`k = 2 / (period + 1)`。
/// 起点用简单平均是 TA-Lib 默认的做法，换个起点的软件只会在最前面的几十根上有细小的差别。
/// 与 Web 的 `ema.ts`、后端的 `ema.go` 同一个公式（三处用同样的算例守着），图上的线才和推送金叉死叉判断的那条是同一条。
public enum BinanceEMA {
    /// series 返回与 `closes` 等长的数组，好与 K 线一一对齐；前 `period - 1` 根没有值（nil），曲线从第 `period` 根才开始。
    /// `period` 不是正整数，或者收盘价不够一个 `period`，全是 nil：宁可不画，也不画出没有意义的线。
    public static func series(_ closes: [Double], period: Int) -> [Double?] {
        var values = [Double?](repeating: nil, count: closes.count)
        guard period >= 1, closes.count >= period else { return values }
        let weight = 2 / Double(period + 1)
        var previous = closes[..<period].reduce(0, +) / Double(period)
        values[period - 1] = previous
        for index in period..<closes.count {
            previous = closes[index] * weight + previous * (1 - weight)
            values[index] = previous
        }
        return values
    }
}
