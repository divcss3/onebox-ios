import OneBoxDesign
import SwiftUI

extension ClashTone {
    /// color 是文字与色点的颜色：中性的用次要文字色，免得「未测速」看着像告警；文字本身总写明结果，颜色不是唯一的信息。
    var color: Color {
        switch self {
        case .success: Color.success
        case .warning: Color.warning
        case .danger: Color.danger
        case .muted: Color.inkSoft
        }
    }
}
