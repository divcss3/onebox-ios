import Foundation

/// SystemMessages 是「系统管理」页面上固定的中文，除标了「iOS 独有」的几条，都与 Web 的 `frontend/web/src/modules/system/` 逐字一致。
public enum SystemMessages {
    // MARK: 读取

    public static let loadFailureTitle = "无法加载设置"
    /// groupGone 是某一组的二级页还开着、服务器却不再给这一组时的说明：iOS 独有。
    public static let groupGone = "这一组设置现在读不到，服务器可能换了版本。返回上一页看看。"

    // MARK: 整组保存

    public static let save = "保存"
    public static let restoreDefault = "恢复默认"
    public static let saved = "已保存"

    /// paste 是密钥还没有值时输入框里的占位。
    public static func paste(_ label: String) -> String { "粘贴 \(label)" }

    // MARK: 余额卡

    public static let balanceLoading = "正在查询…"
    public static let refresh = "刷新"

    public static func refreshBalanceLabel(_ title: String) -> String { "刷新 \(title) 余额" }

    // MARK: 发送测试

    public static let sendTest = "发送测试"

    public static func testedAt(_ time: String) -> String { "测试于 \(time)" }

    // MARK: 成员

    public static let membersTitle = "成员"
    public static let membersIntro = "成员能登录，但只能用你授权的应用。"
    public static let membersLoadFailureTitle = "无法加载成员"
    public static let superSummary = "超级管理员，能用全部应用"
    public static let noApps = "没有授权应用"
    public static let noMembers = "还没有成员。"
    public static let addMember = "添加成员"
    public static let grant = "授权"
    public static let remove = "删除"
    public static let confirmRemove = "确认删除"
    public static let cancel = "取消"
    public static let removed = "已删除"
    public static let add = "添加"
    public static let added = "已添加"
    public static let grantTitle = "授权应用"
    public static let emailLabel = "邮箱"
    public static let appsLegend = "可用的应用"
    public static let noAssignable = "没有可以授权的应用。"

    public static let removeTitle = "删除成员"

    public static func grantLabel(_ email: String) -> String { "修改 \(email) 的授权" }
    public static func removeLabel(_ email: String) -> String { "删除成员 \(email)" }

    public static func removeMessage(_ email: String) -> String { "\(email) 将不能再登录，已登录的设备也会退出。" }

    // MARK: 日志

    public static let logsTitle = "日志"
    public static let logsIntro = "只读查看本机 systemd 服务的最近日志。"
    public static let logsLoadFailureTitle = "无法加载日志"
    public static let noLogs = "没有符合条件的日志。"
    public static let logsTruncatedNote = "日志较多，只显示最新的一部分。"
    public static let logsCopied = "已复制日志"
    public static let copy = "复制"
    public static let autoRefresh = "自动刷新"
    public static let serviceLabel = "服务"
    public static let timeLabel = "时间"
    public static let linesLabel = "行数"
    public static let keywordLabel = "关键词"
    public static let keywordPlaceholder = "按关键词筛选"
    public static let levelLabel = "级别"
    public static let levelAll = "全部"
    public static let levelWarn = "WARN"
    public static let levelError = "ERROR"
    public static let levelInfo = "INFO"
    public static let levelWordError = "错误"
    public static let levelWordWarn = "警告"
    public static let range15m = "15 分钟"
    public static let range1h = "1 小时"
    public static let range6h = "6 小时"
    public static let range24h = "24 小时"
    public static let lines100 = "100 行"
    public static let lines200 = "200 行"
    public static let lines500 = "500 行"
    public static let lines1000 = "1000 行"
}
