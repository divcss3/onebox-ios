import Foundation

/// NoteTone 是状态行的口气，机箱传感器与插座接收口共用：`ok` 正常，`idle` 还在等或还没接上（出厂的样子，不用警报的口气），
/// `warn` 数据可能过期或断了，`error` 出了故障。页面据此选圆点的颜色。
public enum NoteTone: Sendable, Equatable {
    case ok, idle, warn, error
}

/// StatusNote 是一句话的状态说明；一切正常、数字本身就是答案时没有话可说，调用方拿到的是 nil。
public struct StatusNote: Sendable, Equatable {
    public let tone: NoteTone
    public let text: String

    public init(tone: NoteTone, text: String) {
        self.tone = tone
        self.text = text
    }
}
