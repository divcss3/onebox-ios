import Foundation

/// FundType 是一只基金跟踪的是哪一类指数，页面上用一个小徽标表示。对应 Web 的 `fundType.ts`。
public enum FundType: Sendable, Equatable {
    /// logo 是景顺长城的标志：它家的基金不管跟踪什么都用它。
    case logo
    /// index 是一个指数徽标：`text` 写在徽标里，`tone` 决定颜色。
    case index(text: String, tone: IndexTone)

    public enum IndexTone: Sendable, Equatable {
        case nasdaq, sp500, russell
    }

    /// of 按基金名称里的关键字判断它属于哪一类：数据里没有基金跟踪什么指数，只能看名字。
    /// 顺序就是优先级：景顺的基金不管跟踪什么都用它家的 logo；名字里同时提到几个指数时，纳指排在最前。
    public static func of(_ name: String) -> FundType? {
        let n = name.lowercased()
        if n.contains("景顺") { return .logo }
        if n.contains("纳斯达克") || n.contains("纳指") { return .index(text: "100", tone: .nasdaq) }
        if n.contains("标普") || n.contains("s&p") { return .index(text: "500", tone: .sp500) }
        if n.contains("美国成长") || n.contains("罗素") || n.contains("russell") {
            return .index(text: "1000", tone: .russell)
        }
        return nil
    }
}
