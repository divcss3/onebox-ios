import Foundation

/// FundMessages 是基金页上固定的中文，与 Web 的 `FundView.vue`、`FundCard.vue` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。
/// 含数字的句子是 `static func` 模板，不在守卫范围内，但措辞同样照抄 Web；iOS 独有的几条在注释里标明。
public enum FundMessages {
    public static let empty = "还没有持仓，点「添加基金」开始记账。"
    public static let historyOnly = "当前没有在持仓的基金；以下为历史汇总"
    public static let noNavDate = "，尚无净值日"
    public static let dailyLabel = "当日收益"
    public static let totalLabel = "累计收益"
    public static let navDateLabel = "净值日"
    public static let navBehind = "等待净值公布"
    public static let calendarDegraded = "取不到节假日数据，开放日按周一到周五估算"

    public static let holdingsTitle = "持仓"
    public static let noHoldings = "当前没有持仓。"
    public static let sortLabel = "持仓排序"
    public static let sortValue = "市值"
    public static let sortDaily = "日收益"
    public static let sortTotal = "总收益"

    public static let valueLabel = "市值"
    public static let dailyShort = "日收益"
    public static let totalShort = "总收益"

    /// loadFailureTitle 是读不到持仓时提示的标题。iOS 独有：Web 只写失败原因本身。
    public static let loadFailureTitle = "无法读取持仓"

    /// historyOnlyNote 是没有持仓、只剩归档时汇总卡上的说明；`hasNavDate` 为假时补一句尚无净值日。
    public static func historyOnlyNote(hasNavDate: Bool) -> String {
        historyOnly + (hasNavDate ? "" : noNavDate) + "。"
    }

    /// dcaBadge 是定投徽标「定 100」。
    public static func dcaBadge(_ amount: String) -> String { "定 \(amount)" }
    /// pendingBadge 是待确认徽标「待确认 2 笔」。
    public static func pendingBadge(_ count: Int) -> String { "待确认 \(count) 笔" }
}
