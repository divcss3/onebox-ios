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

    /// pickChoice 是候选项菜单按钮的读屏名字：iOS 独有。
    public static func pickChoiceLabel(_ label: String) -> String { "选择 \(label)" }

    /// pickOrType 是带候选项的输入框还没有值时的占位：iOS 独有。
    public static let pickOrType = "选择或直接输入"

    // MARK: 候选项

    public static let unset = "（未设置）"
    public static let reloadChoices = "重新加载"

    public static func reloadChoicesLabel(_ label: String) -> String { "重新加载 \(label) 的候选项" }

    public static func notInChoices(_ value: String) -> String { "\(value)（不在候选项里）" }

    // MARK: 余额卡

    public static let balanceLoading = "正在查询…"
    public static let refresh = "刷新"

    public static func refreshBalanceLabel(_ title: String) -> String { "刷新 \(title) 余额" }

    // MARK: DeepSeek 专门版式（与 Web `DeepSeekForm.vue` 一致，不用目录里的长 label）

    public static let deepSeekPricingSection = "计费单价"
    public static let deepSeekPricingUnit = "元 / 百万 Token"
    public static let deepSeekIdlePrice = "空闲价"
    public static let deepSeekPeakPrice = "高峰价"
    public static let deepSeekPriceHit = "缓存命中输入"
    public static let deepSeekPriceMiss = "缓存未命中输入"
    public static let deepSeekPriceOut = "输出（含思考）"
    public static let deepSeekPeakSection = "高峰与节假日"
    public static let deepSeekBeijingTime = "北京时间"
    public static let deepSeekPeakDays = "高峰日"
    public static let deepSeekPeakHours = "高峰时段"
    public static let deepSeekHolidayURL = "节假日数据地址"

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
}
