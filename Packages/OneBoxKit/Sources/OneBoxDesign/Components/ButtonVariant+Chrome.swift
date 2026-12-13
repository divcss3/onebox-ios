import SwiftUI

/// ButtonChrome 是 `ButtonVariant` 对应的系统按钮样式种类，供 `OneBoxButton` 与单测共用。
public enum ButtonChrome: String, Sendable, CaseIterable {
    /// glassProminent 是强调色的液态玻璃实心按钮（主操作、方向、危险确认）。
    case glassProminent
    /// glass 是同色系的液态玻璃淡底按钮（次要、危险入口）。
    case glass
    /// plain 是无底的文字按钮。
    case plain
}

extension ButtonVariant {
    /// chrome 把 variant 映射到系统玻璃按钮样式。
    public var chrome: ButtonChrome {
        switch self {
        case .primary, .dangerSolid, .rise, .fall: .glassProminent
        case .secondary, .danger: .glass
        case .plain: .plain
        }
    }

    /// glassTint 是玻璃按钮的 `.tint` 着色；plain 为 nil。
    public var glassTint: Color? {
        switch self {
        case .primary: Token.accent
        case .secondary: Token.link
        case .plain: nil
        case .danger: Token.danger
        case .dangerSolid: Token.dangerSolid
        case .rise: Token.riseSolid
        case .fall: Token.fallSolid
        }
    }
}
