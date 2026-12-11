import OneBoxDesign
import SwiftUI

extension BinanceTone {
    /// color 是盈亏数的颜色：涨红跌绿，零用正文色。
    var color: Color {
        switch self {
        case .rise: Token.rise
        case .fall: Token.fall
        case .neutral: Token.ink
        }
    }
}

extension BinanceGauge.Tone {
    var color: Color {
        switch self {
        case .rise: Token.rise
        case .fall: Token.fall
        }
    }
}
