import Foundation

/// SystemMessages 是「系统管理」页面上固定的中文，除标了「iOS 独有」的几条，都与 Web 的 `SystemView.vue`、`SettingField.vue`、
/// `GroupBalance.vue`、`GroupTest.vue` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。
/// 带参数的句子写成函数：它们不是固定文案，格式也与 Web 的模板一致。
public enum SystemMessages {
    // MARK: 读取

    public static let loadFailureTitle = "无法加载设置"
    /// groupGone 是某一组的二级页还开着、服务器却不再给这一组时的说明：iOS 独有，Web 的分区之间不是页面的前进后退，没有这回事。
    public static let groupGone = "这一组设置现在读不到，服务器可能换了版本。返回上一页看看。"

    // MARK: 设置项

    public static let save = "保存"
    /// restoreDefault 是有默认值、又保存过的项上的一键恢复：iOS 独有，Web 靠清空输入框再保存，手机上清空一个框没那么顺手。
    public static let restoreDefault = "恢复默认"
    public static let saved = "已保存"
    public static let restored = "已恢复默认"
    public static let cleared = "已清除"

    /// paste 是密钥还没有值时输入框里的占位。
    public static func paste(_ label: String) -> String { "粘贴 \(label)" }

    /// hint 是输入框下的提示：设置的说明，有默认值就在后面带上（清空后保存会回到它）。
    public static func hint(_ description: String, defaultValue: String) -> String {
        "\(description)默认 \(defaultValue)。"
    }

    /// updatedBy 写谁在什么时候保存过它；时间已经是读者时区的写法。
    public static func updatedBy(_ by: String, at time: String) -> String { "\(by) 更新于 \(time)" }

    /// saveLabel 与 `reloadChoicesLabel` 是读屏软件用的名字：一页有很多设置项，按钮要说清是哪一项的。
    public static func saveLabel(_ label: String) -> String { "保存 \(label)" }
    public static func restoreDefaultLabel(_ label: String) -> String { "恢复默认 \(label)" }

    // MARK: 候选项

    public static let unset = "（未设置）"
    public static let choicesLoading = "正在加载候选项…"
    public static let reloadChoices = "重新加载"

    /// pickChoice 是候选项菜单按钮的读屏名字：iOS 独有，Web 的候选项就是下拉框本身。
    public static func pickChoiceLabel(_ label: String) -> String { "选择 \(label)" }
    public static func reloadChoicesLabel(_ label: String) -> String { "重新加载 \(label) 的候选项" }

    /// notInChoices 标出已保存的值不在候选项里：候选项只是参考，这个值仍然有效、仍然留着。
    public static func notInChoices(_ value: String) -> String { "\(value)（不在候选项里）" }

    /// choiceCount 在服务器的说明（可能为空）后面写候选项有几项。
    public static func choiceCount(note: String, count: Int) -> String { "\(note)共 \(count) 项" }

    // MARK: 余额

    public static let balanceTitle = "账户余额"
    public static let balanceLoading = "正在查询…"
    public static let refresh = "刷新"

    public static func checkedAt(_ time: String) -> String { "查询于 \(time)" }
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

    /// removeTitle 是删除确认弹窗的标题：iOS 独有，Web 是同一个按钮先变成「确认删除」，没有单独的标题。
    public static let removeTitle = "删除成员"

    /// grantLabel 与 `removeLabel` 是读屏软件用的名字：名单里有好几行，按钮要说清是哪个成员的。
    public static func grantLabel(_ email: String) -> String { "修改 \(email) 的授权" }
    public static func removeLabel(_ email: String) -> String { "删除成员 \(email)" }

    /// removeMessage 是删除确认弹窗里的说明：iOS 独有。删掉成员的同时服务器会结束他的全部登录（`auth` 的 `Remove`），所以如实写出来。
    public static func removeMessage(_ email: String) -> String { "\(email) 将不能再登录，已登录的设备也会退出。" }
}
