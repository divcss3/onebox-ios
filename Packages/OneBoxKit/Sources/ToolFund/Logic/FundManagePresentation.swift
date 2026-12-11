import Foundation
import OneBoxCore

/// FundManagePresentation 是流水、待确认与已归档几处的文字，口径对应 Web 的 `FundCard.vue`、`TransactionsDialog.vue`、`FundView.vue`。
public enum FundManagePresentation {
    /// kindLabel 是流水种类的中文；服务器日后多出的新种类不认识，就原样写出来，不让整行变空白。
    public static func kindLabel(_ kind: String) -> String {
        switch kind {
        case "buy": "买入"
        case "dca": "定投"
        case "sell": "卖出"
        case "calibrate": "校准"
        default: kind
        }
    }

    /// statusLabel 是流水状态的中文；不认识的原样写出。
    public static func statusLabel(_ status: String) -> String {
        switch status {
        case "pending": "待确认"
        case "confirmed": "已确认"
        default: status
        }
    }

    // MARK: 详情页

    /// holdingsLine 是详情页里「份额 1,234.5 · 成本 ¥1,200.00」。
    public static func holdingsLine(_ fund: Fund) -> String {
        "份额 \(FundFormat.shares(fund.shares)) · 成本 ¥\(FundFormat.money(fund.cost))"
    }

    /// pendingLine 是一笔待确认的「2026-12-08 · 买入 · ¥100.00」；还没有金额（卖出按份额）就没有最后一段。
    public static func pendingLine(_ item: PendingItem) -> String {
        var line = "\(item.tradeDate) · \(kindLabel(item.kind))"
        if let amount = item.amount { line += " · ¥\(FundFormat.money(amount))" }
        return line
    }

    // MARK: 流水

    /// transactionTitle 是流水的第一行：「2026-12-08 · 买入 · 待确认」。
    public static func transactionTitle(_ tx: FundTransaction) -> String {
        "\(tx.tradeDate) · \(kindLabel(tx.kind)) · \(statusLabel(tx.status))"
    }

    /// transactionDetail 是第二行：有哪项写哪项，「金额 100.00 · 份额 66.6667 · 净值 1.5」；一项都没有就没有这一行。
    /// 净值按原样写（JavaScript 的 `String(number)`），不补零、不取整：它是基金公司公布的数，四位小数。
    public static func transactionDetail(_ tx: FundTransaction) -> String? {
        var parts: [String] = []
        if let amount = tx.amount { parts.append("金额 \(FundFormat.money(amount))") }
        if let shares = tx.shares { parts.append("份额 \(FundFormat.shares(shares))") }
        if let nav = tx.nav { parts.append("净值 \(FundFormat.plain(nav))") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // MARK: 已归档

    /// archivedName 是已归档基金的名字：名字是空的就写代码（Web 的 `item.name || item.code`，不裁空白）。
    public static func archivedName(_ item: ArchivedFund) -> String {
        item.name.isEmpty ? item.code : item.name
    }

    /// archivedLine 是名字下面那一行的文字部分：「000009 · 已实现收益」，金额另起一个有颜色的片段接在后面。
    public static func archivedLine(_ item: ArchivedFund) -> String {
        "\(item.code) · 已实现收益"
    }

    public static func archivedRealized(_ item: ArchivedFund) -> String {
        FundFormat.money(item.realized, sign: true)
    }

    /// archivedSummary 是那一行给读屏的整句话：「000009 · 已实现收益 +50.00」。分隔自己写好，不靠系统在两个片段之间插。
    public static func archivedSummary(_ item: ArchivedFund) -> String {
        "\(archivedLine(item)) \(archivedRealized(item))"
    }
}
