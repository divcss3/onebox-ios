import Observation

/// LeaveGuard 是「还有没做完的内容」的登记处，对应 Web 的 `useLeaveGuard`：
/// 工具有未完成的内容时把 `isDirty` 置真（并可改 `message` 说明丢掉什么），外壳在切换应用、退出登录之前据此弹确认。
/// 目前只有违章举报用得到：视频传到一半、截图选到一半时误离开，这些都要重来。
@MainActor @Observable
public final class LeaveGuard {
    /// defaultMessage 是没说明具体内容时的提示。
    public static let defaultMessage = "还有没做完的内容，现在离开会丢掉它们。"

    public var isDirty = false
    public var message = LeaveGuard.defaultMessage

    public init() {}

    /// reset 清掉标记并换回默认提示：切换应用时，上一个应用留下的不能带到下一个。
    public func reset() {
        isDirty = false
        message = Self.defaultMessage
    }
}
