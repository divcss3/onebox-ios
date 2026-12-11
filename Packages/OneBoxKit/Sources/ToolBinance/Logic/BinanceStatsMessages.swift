import Foundation

/// BinanceStatsMessages 是「收益」卡（统计加盈亏日历）上固定的中文，与 Web 的 `StatsCard.vue`、`PnlCalendar.vue` 逐字一致
/// （`scripts/ios-app-strings.test.mjs` 守着）。含数字的句子是 `static func` 模板，不在守卫范围内，措辞同样照抄 Web；
/// iOS 独有的几条在注释里标明。
public enum BinanceStatsMessages {
    public static let title = "收益"
    public static let historyTitle = "历史"
    /// pending 是账本还没开始记账时统计的位置：不画 0，一排零会被当成「今天没赚没亏」。
    public static let pending = "收益统计还在准备：OneBox 读到第一批收入流水之后就会显示。"
    public static let calendarLoading = "日历正在读取；读不到时会自动重试。"

    public static let todayLabel = "今日"
    public static let monthLabel = "本月"
    public static let yearLabel = "本年"
    public static let totalLabel = "累计"

    public static let granularity = "日历粒度"
    public static let monthMode = "月"
    public static let yearMode = "年"
    public static let previousPeriod = "上一期"
    public static let nextPeriod = "下一期"
    public static let weekdays = ["一", "二", "三", "四", "五", "六", "日"]
    /// profit 与 loss 是金额前面的词：盈亏不带正负号，只靠颜色说，读屏软件看不见颜色，就读这个词。
    public static let profit = "盈利"
    public static let loss = "亏损"

    /// calendarHint 是日历上面明细一行的提示。iOS 独有：Web 的格子靠鼠标停在上面出现说明，手机上没有悬停，改成点一格。
    public static let calendarHint = "点一格，查看明细"
    /// todayMark 是读屏软件读到今天那一格时补的一句。iOS 独有：Web 靠格子的底色。
    public static let todayMark = "今天"

    /// capital 是统计上面的一行：当前资金与起始资金。
    public static func capital(current: String, start: String) -> String {
        "当前资金 \(current) 美元，起始 \(start) 美元"
    }

    /// monthTitle 是月视图的标题「2026-11」，也是找这个月合计时用的标签；月份补成两位。
    public static func monthTitle(year: Int, month: Int) -> String { "\(year)-\(month < 10 ? "0" : "")\(month)" }
    /// yearTitle 是年视图的标题「2026年」。
    public static func yearTitle(year: Int) -> String { "\(year)年" }
    /// monthName 是年视图里一个月的名字「11月」。
    public static func monthName(_ month: Int) -> String { "\(month)月" }

    /// summaryLead、金额、summaryMiddle 与收益率连起来是日历下面的合计：「2026-11 合计盈利 185.40 美元，收益率 16.93%」。
    /// `sense` 是「盈利」「亏损」或空串（读作 0.00 的不说）；金额与收益率各自上色，所以分段给。
    public static func summaryLead(title: String, sense: String) -> String { "\(title) 合计\(sense) " }
    public static let summaryMiddle = " 美元，收益率 "
    /// noTrades 是这一页没有交易记录时的合计位置。
    public static func noTrades(title: String) -> String { "\(title) 没有交易记录。" }

    /// dayDetail 是点一格之后的明细，也是读屏软件读这一格的整句：「2026-12-01：+8.45 美元，收益率 +0.85%」。
    public static func dayDetail(date: String, amount: String, ratio: String) -> String {
        "\(date)：\(amount) 美元，收益率 \(ratio)"
    }
}
