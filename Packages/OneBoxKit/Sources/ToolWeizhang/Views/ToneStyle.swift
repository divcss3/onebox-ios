import OneBoxDesign
import SwiftUI

extension WeizhangTone {
    /// dotColor 是色点的颜色；色点只是辅助，旁边总有一个说明状态的字。
    var dotColor: Color {
        switch self {
        case .success: Color.success
        case .warning: Color.warning
        case .danger: Color.danger
        case .muted: Color.inkMuted
        }
    }

    /// textColor 是状态词的颜色：中性的用次要文字色，免得「待提交」看着像告警。
    var textColor: Color {
        switch self {
        case .success: Color.success
        case .warning: Color.warning
        case .danger: Color.danger
        case .muted: Color.inkSoft
        }
    }
}
