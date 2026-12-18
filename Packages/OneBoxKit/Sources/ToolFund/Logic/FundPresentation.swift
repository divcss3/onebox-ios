import Foundation
import OneBoxCore

/// FundPresentation 是持仓页上各块的文字与语气，口径对应 Web 的 `FundView.vue`、`FundCard.vue` 里的 `computed`。
public enum FundPresentation {
    /// displayName 是卡片上写的名字：名字是空白（刚添加、还没查到）就写代码。
    public static func displayName(_ fund: Fund) -> String {
        let name = fund.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? fund.code : name
    }

    /// codeLine 是名字下面那一行「021000 · 12-14」：净值日只写月份和日期，不显示年份；还没有净值时写破折号。
    public static func codeLine(_ fund: Fund) -> String {
        let date = fund.navDate.map(monthDay) ?? Format.noFigure
        return "\(fund.code) · \(date)"
    }

    /// monthDay 把接口的 `YYYY-MM-DD` 净值日截成「MM-DD」；不是长日期的原样返回，免得越界。
    private static func monthDay(_ iso: String) -> String {
        iso.count >= 10 ? String(iso.dropFirst(5)) : iso
    }

    /// changeText 是日涨跌幅「+1.23%」；基金公司还没公布时没有。
    public static func changeText(_ fund: Fund) -> String? {
        fund.changePct.map(FundFormat.change)
    }

    /// dcaBadge 在开了定投时是「定 100」。
    public static func dcaBadge(_ fund: Fund) -> String? {
        fund.dcaAmount > 0 ? FundMessages.dcaBadge(FundFormat.plain(fund.dcaAmount)) : nil
    }

    /// pendingBadge 在有待确认的流水时是「待确认 2 笔」。
    public static func pendingBadge(_ fund: Fund) -> String? {
        fund.pending.isEmpty ? nil : FundMessages.pendingBadge(fund.pending.count)
    }

    /// cardSummary 是列表里整张卡片读给读屏软件的一句话：卡片是进详情页的链接，链接会把里面的文字拼成一句，
    /// 顺序与分隔由系统定；这里自己写好——名字，代码与净值日，涨跌幅，市值、日收益、总收益，开了定投与有待确认时再各加一段。
    public static func cardSummary(_ fund: Fund) -> String {
        var parts = [displayName(fund), codeLine(fund)]
        if let change = changeText(fund) { parts.append(change) }
        parts.append("\(FundMessages.valueLabel) \(FundFormat.money(fund.value))")
        parts.append("\(FundMessages.dailyShort) \(FundFormat.money(fund.daily, sign: true))")
        parts.append("\(FundMessages.totalShort) \(FundFormat.money(fund.totalReturn, sign: true))")
        if let dca = dcaBadge(fund) { parts.append(dca) }
        if let pending = pendingBadge(fund) { parts.append(pending) }
        return parts.joined(separator: "，")
    }

    /// totalValue 是汇总卡上最大的那个数：「¥52,386.41」。
    public static func totalValue(_ summary: FundSummary) -> String {
        "¥" + FundFormat.money(summary.value)
    }

    /// dailyLine 与 totalLine 是汇总卡上的两行：「当日收益 +312.75」「累计收益 +5,206.91」。
    public static func dailyLine(_ summary: FundSummary) -> String {
        "\(FundMessages.dailyLabel) \(FundFormat.money(summary.daily, sign: true))"
    }

    public static func totalLine(_ summary: FundSummary) -> String {
        "\(FundMessages.totalLabel) \(FundFormat.money(summary.totalReturn, sign: true))"
    }

    /// navDateLine 是汇总卡上的「净值日 2026-12-05」；组合还没有净值日就没有这一行。
    public static func navDateLine(_ summary: FundSummary) -> String? {
        summary.navDate.map { "\(FundMessages.navDateLabel) \($0)" }
    }

    /// historyOnlyNote 在没有持仓、只剩归档的基金时说明下面是历史汇总。
    public static func historyOnlyNote(_ payload: FundsPayload) -> String? {
        guard payload.funds.isEmpty, !payload.archived.isEmpty else { return nil }
        return FundMessages.historyOnlyNote(hasNavDate: payload.summary.navDate != nil)
    }

    /// sortName 是排序项的名字，sortTitle 在正在用的那一项后面加方向箭头：「市值 ↓」。
    public static func sortName(_ field: FundSortField) -> String {
        switch field {
        case .value: FundMessages.sortValue
        case .daily: FundMessages.sortDaily
        case .totalReturn: FundMessages.sortTotal
        }
    }

    public static func sortTitle(_ field: FundSortField, current: FundSort) -> String {
        let name = sortName(field)
        guard current.field == field else { return name }
        return name + (current.desc ? " ↓" : " ↑")
    }
}
