import Foundation

/// FundReturnMessages 是「收益」卡上固定的中文，与 Web 的 `FundView.vue`、`ProfitCalendar.vue`、`range.ts` 逐字一致
/// （`scripts/ios-app-strings.test.mjs` 守着）。含数字的句子是 `static func` 模板，不在守卫范围内，措辞同样照抄 Web；
/// iOS 独有的几条在注释里标明。
public enum FundReturnMessages {
    public static let title = "收益"
    public static let empty = "还没有历史曲线，添加基金并等净值公布后出现。"

    public static let rangeLabel = "区间"
    public static let range30 = "近30天"
    public static let range90 = "近90天"
    public static let range365 = "近1年"
    public static let rangeYearToDate = "今年"
    public static let rangeAll = "全部"

    public static let periodReturn = "区间收益"
    public static let winLoss = "盈/亏天数"
    public static let rate = "收益率"

    public static let viewLabel = "收益视图"
    public static let viewChart = "累计收益"
    public static let viewCalendar = "单日盈亏"

    public static let noData = "这个区间没有数据"
    public static let chartLabel = "累计收益折线图"

    public static let calendarGranularity = "日历粒度"
    public static let monthMode = "月"
    public static let yearMode = "年"
    public static let previousPeriod = "上一期"
    public static let nextPeriod = "下一期"
    public static let weekdays = ["一", "二", "三", "四", "五"]
    public static let restMark = "休"
    public static let pendingMark = "—"

    /// loadFailureTitle 是读不到收益曲线时提示的标题。iOS 独有：Web 只写失败原因本身。
    public static let loadFailureTitle = "无法读取收益"
    /// tapHint 是曲线上方的操作提示。iOS 独有：触屏既能点也能按住拖动，措辞照用户给的截图，与 Web 鼠标移动的那一句不同。
    public static let tapHint = "点击或拖动曲线查看明细"
    /// iOS 独有：单日盈亏月视图统计行的「本月盈亏」标签，Web 日历尚无这一行。
    public static let monthPeriodReturn = "本月盈亏"
    /// iOS 独有：单日盈亏月视图统计行的「本月收益率」标签，Web 日历尚无这一行。
    public static let monthRate = "本月收益率"
    /// iOS 独有：单日盈亏年视图统计行的「本年盈亏」标签。
    public static let yearPeriodReturn = "本年盈亏"
    /// iOS 独有：单日盈亏年视图统计行的「本年收益率」标签。
    public static let yearRate = "本年收益率"
    /// monthStepperTitle 是月历翻页器中间的「2026年12月」。
    public static func monthStepperTitle(year: Int, month: Int) -> String { "\(year)年\(month)月" }
    /// calendarHint 是日历下面明细一行的提示。iOS 独有：Web 的格子没有明细。
    public static let calendarHint = "点一格，查看明细"
    /// restDay 是点一个休息日之后的说明。iOS 独有：Web 的格子没有明细，只有格子里的字。
    public static let restDay = "休息日"
    /// pendingNav 是点一个净值还没公布的日子之后的说明。iOS 独有：理由同 `restDay`。
    public static let pendingNav = "净值还没公布"
    /// noRecord 是点一个没有记录的日子或月份之后的说明。iOS 独有：理由同 `restDay`。
    public static let noRecord = "没有记录"
    /// iOS 独有：读屏软件读一格时说明哪天是周几，Web 的格子靠位置表达。
    public static let weekdayNames = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
    /// iOS 独有：读屏软件读到今天那一格时补一句；Web 靠格子的底色。
    public static let todayMark = "今天"

    /// winLossText 是「盈/亏天数」的值：「5/3」。
    public static func winLossText(win: Int, loss: Int) -> String { "\(win)/\(loss)" }
    /// monthTitle 是月视图的标题「2026-11」；月份补成两位。
    public static func monthTitle(year: Int, month: Int) -> String { "\(year)-\(month < 10 ? "0" : "")\(month)" }
    /// yearTitle 是年视图的标题「2026年」。
    public static func yearTitle(year: Int) -> String { "\(year)年" }
    /// monthName 是年视图里一个月的名字「11月」。
    public static func monthName(_ month: Int) -> String { "\(month)月" }
}
