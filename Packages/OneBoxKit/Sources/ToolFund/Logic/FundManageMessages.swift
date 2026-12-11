import Foundation

/// FundManageMessages 是基金页上写操作（添加、校准、买入与卖出、定投、改名、流水、归档与已归档）的固定中文，
/// 与 Web 的各个对话框、`FundView.vue`、`FundCard.vue`、`validate.ts` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。
/// 含变量的句子是 `static func` 模板，不在守卫范围内，措辞同样照抄 Web；iOS 独有的几条在注释里标明。
public enum FundManageMessages {
    // MARK: 通用按钮

    public static let cancel = "取消"
    public static let save = "保存"
    public static let submit = "提交"
    /// close 是流水弹层右上角的按钮。iOS 独有：Web 的对话框用右上角的关闭图标。
    public static let close = "完成"

    // MARK: 持仓页与详情页

    public static let addFund = "添加基金"
    public static let calibrate = "校准持仓"
    public static let trade = "买入·卖出"
    public static let dca = "定投"
    public static let transactions = "流水"
    public static let rename = "改名"
    public static let archive = "归档"
    public static let pendingTitle = "待确认"
    public static let revoke = "撤销"
    /// fundGone 是详情页开着、这只基金却不在持仓里了（被归档或删除）时的说明。iOS 独有：Web 的卡片就地展开，不会遇到这种事。
    public static let fundGone = "这只基金已不在持仓里，可能已被归档。"

    // MARK: 添加基金

    public static let addDescription = "份额和持有收益从基金 App 抄过来，两个都不填就只建基金。"
    public static let add = "添加"
    public static let codeLabel = "基金代码"
    public static let nameLabel = "名称"
    public static let nameHint = "可空，空则按代码查询"
    public static let sharesLabel = "持有份额"
    public static let holdingLabel = "持有收益"
    public static let holdingHint = "盈利为正，亏损为负"
    public static let dcaLabel = "每日定投（元）"
    public static let added = "已添加基金"

    // MARK: 校准、定投、改名

    public static let calibrateDescription = "以最新净值日为准整体重置持仓；待确认的买入保留。"
    public static let calibrated = "已校准持仓"
    public static let dcaDescription = "金额为 0 表示关闭定投；开放日自动记一笔。"
    public static let dcaOff = "已关闭定投"
    public static let dcaUpdated = "定投已更新"
    public static let renamed = "已改名"

    // MARK: 买入与卖出

    public static let sideLabel = "交易方向"
    public static let buy = "买入"
    public static let sell = "卖出"
    public static let amountLabel = "金额（元）"
    public static let sellSharesLabel = "卖出份额"
    public static let sellAll = "全部卖出"
    public static let dateLabel = "交易日期"
    public static let dateHint = "YYYY-MM-DD，可空"
    public static let tradePending = "，待净值公布后确认"

    // MARK: 流水与撤销

    public static let noTransactions = "还没有流水。"
    public static let revoked = "已撤销"
    public static let confirmRevoke = "确认撤销"
    /// revokeTitle 是撤销一笔流水的确认框的标题。iOS 独有：Web 是两步按钮，点第二下才算确认，没有标题。
    public static let revokeTitle = "撤销这笔流水？"
    /// revokeNote 是确认框里说明后果的一句。iOS 独有：同上。
    public static let revokeNote = "撤销后这笔流水不再计入，持仓会按剩下的流水重新计算。"

    // MARK: 归档

    public static let archiveTitle = "归档基金"
    public static let archiveDescription = "按最新净值结清持仓，当时的收益固化为已实现收益；待确认的买入会被删除，定投会关闭。"
    public static let archiveWarning = "确认后将立即结清持仓并关闭定投，此操作不可在对话框里撤销。"
    public static let confirmArchive = "确认归档"
    public static let archived = "已归档"

    // MARK: 已归档区

    public static let archivedTitle = "已归档"
    public static let restore = "恢复"
    public static let restored = "已恢复"
    public static let remove = "彻底删除"
    public static let confirmRemove = "确认删除"
    public static let removeWarning = "将连历史与快照一起删除，累计收益曲线会永久改变，且无法恢复。"
    public static let removed = "已彻底删除"

    // MARK: 校验

    public static let codeInvalid = "基金代码为 6 位数字"
    public static let nameInvalid = "名称长度为 1–60 个字符"
    public static let sharesRange = "持有份额须在 0 到 10 亿之间"
    public static let holdingRange = "持有收益绝对值不能超过 10 亿"
    public static let holdingPairInvalid = "份额为空或 0 时，持有收益必须为 0 或留空"
    public static let calibratePairInvalid = "份额为 0 时持有收益必须是 0"
    public static let dcaDecimals = "定投金额最多两位小数"
    public static let dcaRange = "定投金额须在 0 到 100000 之间"
    public static let amountDecimals = "金额最多两位小数"
    public static let buyRange = "买入金额须大于 0 且不超过 1 亿元"
    public static let sellRange = "卖出份额须大于 0 且不超过 10 亿份"
    public static let dateFormat = "交易日期须为 YYYY-MM-DD"
    public static let dateMissing = "交易日期不存在"
    public static let dateFuture = "不能记到将来"

    /// 校验里数字字段的名字，拼进「请填写…」「…格式不正确」「…无效」。
    public static let valueLabel = "数值"
    public static let dcaFieldLabel = "每日定投"
    public static let dcaRequiredLabel = "定投金额"
    public static let buyFieldLabel = "买入金额"

    public static func pleaseFill(_ label: String) -> String { "请填写\(label)" }
    public static func malformed(_ label: String) -> String { "\(label)格式不正确" }
    public static func invalid(_ label: String) -> String { "\(label)无效" }

    /// tradeRecorded 是记完一笔买入或卖出的提示：「已记买入，交易日 2026-12-08，待净值公布后确认」。
    public static func tradeRecorded(sideTitle: String, date: String, pending: Bool) -> String {
        "已记\(sideTitle)，交易日 \(date)" + (pending ? tradePending : "")
    }

    /// revokeMessage 是撤销确认框里写明是哪一笔的说明。iOS 独有。
    public static func revokeMessage(_ line: String) -> String { "\(line)\n\(revokeNote)" }

    /// removeTitle 是彻底删除确认框的标题。iOS 独有。
    public static func removeTitle(_ name: String) -> String { "彻底删除\(name)？" }
}
