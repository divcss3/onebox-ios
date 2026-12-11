import Foundation

/// FundEtfMessages 是「纳指 ETF」卡上固定的中文，与 Web 的 `NasdaqEtf.vue`、`etfFormat.ts`、`etfSort.ts` 逐字一致
/// （`scripts/ios-app-strings.test.mjs` 守着）。含数字的句子是 `static func` 模板，不在守卫范围内，措辞同样照抄 Web；
/// iOS 独有的几条在注释里标明。
public enum FundEtfMessages {
    public static let title = "纳指 ETF"
    public static let refresh = "刷新"
    public static let refreshLabel = "刷新纳指 ETF"
    public static let sortLabel = "纳指 ETF 排序"
    public static let empty = "暂无数据"
    public static let partialNotice = "部分数据暂未更新"

    public static let sortReal = "含金量"
    public static let sortGrowth = "增长"
    public static let sortPremium = "溢价"
    public static let sortFee = "费率"

    public static let awardBestReal = "含金量最高"
    public static let awardLowestPremium = "溢价最低"
    public static let awardLowestFee = "费率最低"

    /// loadFailureTitle 是读不到纳指 ETF 时提示的标题。iOS 独有：Web 只写失败原因本身。
    public static let loadFailureTitle = "无法读取纳指 ETF"
    /// unranked 是没有名次的基金（缺含金量，不参与排名）在读屏里的说法。iOS 独有：Web 的名次圆标里是个破折号，读屏软件念不出意思。
    public static let unranked = "暂无名次"

    /// sinceYearEnd 是标题下一行的起点：「2026 年末起」，写的是增长率从哪一年的年末算起。
    public static func sinceYearEnd(baseDate: String) -> String { "\(baseDate.prefix(4)) 年末起" }
    /// navDate 是标题下一行的净值日：「净值 10-22」，日期已经是月-日。
    public static func navDate(_ shortDate: String) -> String { "净值 \(shortDate)" }
    /// quoteTime 是标题下一行的行情时间：「行情 10-23 16:15」。
    public static func quoteTime(_ time: String) -> String { "行情 \(time)" }
    /// rank 是读屏里的名次。iOS 独有：理由同 `unranked`。
    public static func rank(_ rank: Int) -> String { "第 \(rank) 名" }
}
