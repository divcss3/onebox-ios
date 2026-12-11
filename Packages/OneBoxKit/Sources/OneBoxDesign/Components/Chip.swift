import SwiftUI

/// Chip 是一枚小标签：状态、类型、计数。文字用本色、底用同一个色的淡底，深浅两套外观下对比度都够；
/// 不是按钮，不可点（要点的用 `OneBoxButton` 或分组里的行）。
public struct Chip: View {
    public enum Tone: Sendable, Equatable {
        case neutral
        case accent
        case success
        case warning
        case danger
    }

    private let text: String
    private let tone: Tone

    public init(_ text: String, tone: Tone = .neutral) {
        self.text = text
        self.tone = tone
    }

    public var body: some View {
        Text(text)
            .font(Typography.caption.weight(.medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs)
            .background(foreground.opacity(0.12), in: .capsule)
            .lineLimit(1)
            .fixedSize()
    }

    private var foreground: Color {
        switch tone {
        case .neutral: Token.inkSoft
        case .accent: Token.link
        case .success: Token.success
        case .warning: Token.warning
        case .danger: Token.danger
        }
    }
}
