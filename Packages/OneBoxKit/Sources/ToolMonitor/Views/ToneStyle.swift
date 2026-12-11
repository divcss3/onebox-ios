import OneBoxDesign
import SwiftUI

extension UsageTone {
    /// color 是使用率条的颜色：蓝到橙到红只是辅助，数值本身永远写在旁边，不靠颜色传达。
    var color: Color {
        switch self {
        case .normal: Token.accent
        case .warning: Token.warning
        case .danger: Token.danger
        }
    }
}
