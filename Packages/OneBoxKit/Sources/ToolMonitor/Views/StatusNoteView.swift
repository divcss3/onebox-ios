import OneBoxDesign
import SwiftUI

extension NoteTone {
    /// color 是状态行前面圆点的颜色：色点只是辅助，状态本身永远写在旁边的文字里，不靠颜色传达。
    var color: Color {
        switch self {
        case .ok: Token.success
        case .idle: Token.inkMuted
        case .warn: Token.warning
        case .error: Token.danger
        }
    }
}

/// StatusNoteView 是一节里说传感器或插座此刻状态的一句话：前面一个色点，出了故障时文字也用警示色。
/// 没接上是出厂的样子，所以只有「出了故障」才用警报的口气。
struct StatusNoteView: View {
    let note: StatusNote
    let identifier: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Circle()
                .fill(note.tone.color)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(note.text)
                .font(Typography.rowDetail)
                .foregroundStyle(note.tone == .error ? Token.danger : Token.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        // 与卡片里的文字左对齐：状态说明直接放在画布上，没有自己的卡片。
        .padding(.horizontal, Spacing.lg)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}
