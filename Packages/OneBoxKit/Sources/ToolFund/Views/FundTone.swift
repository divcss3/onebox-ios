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
}
