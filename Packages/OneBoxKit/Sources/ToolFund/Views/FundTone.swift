import OneBoxDesign
import SwiftUI

extension FundTone {
    /// style 是这个语气的文字色：红涨绿跌，零用正文色。涨跌同时有正负号，不只靠颜色分辨。
    var style: Color {
        switch self {
        case .rise: Token.rise
        case .fall: Token.fall
        case .neutral: Token.ink
        }
    }

    /// onInkStyle 是反色读数气泡（`ink` 底）里的字色：浅色下气泡深、两色用亮一档，深色下反过来；零用气泡上的主字色。
    var onInkStyle: Color {
        switch self {
        case .rise: Token.riseOnInk
        case .fall: Token.fallOnInk
        case .neutral: Token.canvas
        }
    }
}
