import SwiftUI

extension AttributedString {
    /// append 接一段带颜色与字重的文字：一行里名字加粗、其余是次要色，要拼成同一个 `Text` 才能自然折行。
    /// 字号固定为 `subheadline`（任务行的字号），随系统字号缩放。
    mutating func append(_ text: String, color: Color, weight: Font.Weight = .regular) {
        guard !text.isEmpty else { return }
        var run = AttributedString(text)
        run.foregroundColor = color
        run.font = .subheadline.weight(weight)
        append(run)
    }
}
