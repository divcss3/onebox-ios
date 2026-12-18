import OneBoxDesign
import SwiftUI

extension BinanceTone {
    var color: Color {
        switch self {
        case .rise: Token.rise
        case .fall: Token.fall
        case .neutral: Token.ink
        }
    }

    var chipBackground: Color {
        switch self {
        case .rise: Token.rise.opacity(0.12)
        case .fall: Token.fall.opacity(0.12)
        case .neutral: Token.shade.opacity(0.06)
        }
    }
}
