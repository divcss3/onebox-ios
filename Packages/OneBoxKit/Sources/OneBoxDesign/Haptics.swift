import SwiftUI

/// Haptic 是触觉反馈的语义：页面按「发生了什么」选，不直接碰系统的反馈类型。
/// 成功与失败在结果出来时给；选择在切换与滑动离散值时给；轻与中的撞击给确认类的按压。
public enum Haptic: Sendable, Equatable {
    case success
    case warning
    case error
    case selection
    case light
    case medium

    /// feedback 是对应的系统反馈。
    var feedback: SensoryFeedback {
        switch self {
        case .success: .success
        case .warning: .warning
        case .error: .error
        case .selection: .selection
        case .light: .impact(weight: .light)
        case .medium: .impact(weight: .medium)
        }
    }
}

extension View {
    /// haptic 在 `trigger` 变化时给一次固定的触觉。系统设置里关了触觉就没有，不用自己判断。
    public func haptic<Trigger: Equatable>(_ haptic: Haptic, trigger: Trigger) -> some View {
        sensoryFeedback(haptic.feedback, trigger: trigger)
    }

    /// haptic 在 `trigger` 变化时按新旧值选触觉，返回 nil 就不给：用在「只有变成某个状态才震」的地方。
    public func haptic<Trigger: Equatable>(
        trigger: Trigger, _ choose: @escaping (_ old: Trigger, _ new: Trigger) -> Haptic?
    ) -> some View {
        sensoryFeedback(trigger: trigger) { old, new in choose(old, new)?.feedback }
    }
}
