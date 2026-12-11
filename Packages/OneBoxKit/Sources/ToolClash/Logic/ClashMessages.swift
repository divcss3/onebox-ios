import Foundation

/// ClashMessages 是 Clash 页面上固定的中文，除标了「iOS 独有」的几条，都与 Web 的 `ClashView.vue`、`GroupCard.vue`、
/// `NodeLabel.vue`、`format.ts` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。
public enum ClashMessages {
    // MARK: 读取失败

    public static let readFailureFirst = "无法读取 Clash 的状态"
    public static let readFailureStale = "刷新失败"
    /// willRetry 接在服务器的原话后面：轮询还在继续，读失败不是终点。
    public static let willRetry = "，会继续自动重试"

    // MARK: 连不上 Clash 的原因

    public static let problemUnreachable = "连不上 Clash"
    public static let problemUnauthorized = "控制接口的密钥不对"
    public static let problemInvalidURL = "控制接口的地址不对"
    public static let problemFailed = "Clash 返回了意外的结果"
    /// problemUnknown 给服务器日后新增的原因用：页面也要有话可说。
    public static let problemUnknown = "Clash 现在用不了"

    // MARK: 状态

    /// connected 是状态卡上的文字徽标：iOS 独有，Web 靠顶栏的内核行说明在线，没有单独的徽标；颜色之外要有字。
    public static let connected = "已连接"
    public static let controllerPrefix = "控制接口 "

    // MARK: 模式

    public static let modeTitle = "运行模式"
    public static let modeRule = "规则"
    public static let modeGlobal = "全局"
    public static let modeDirect = "直连"
    public static let noteRule = "按规则分流：命中规则的流量走对应的代理组，其余走兜底。"
    public static let noteGlobal = "全局：所有流量都走「GLOBAL」组里选中的节点，不看规则。"
    public static let noteDirect = "直连：所有流量都直接出去，不经过任何代理。"

    // MARK: 流量

    public static let statDown = "下载"
    public static let statUp = "上传"
    public static let statConnections = "连接数"
    public static let connectionsNote = "当前活跃的连接"
    public static let trafficUnavailable = "流量数据暂时读不到，其余功能不受影响。"

    // MARK: 代理组

    public static let groupsTitle = "代理组"
    public static let groupsNoteGlobal = "全局模式下只有「GLOBAL」组起作用；切回规则模式后才能管理其他组。"
    public static let groupsNoteDirect = "当前是直连模式，所有流量都不走代理；下面的选择要切回规则模式后才起作用。"
    public static let noGroups = "没有可以管理的代理组。在 mihomo 的配置文件里写了 proxy-groups，它们就会出现在这里。"
    public static let test = "测速"
    public static let unpin = "取消固定"
    public static let pinnedMark = "（已固定）"
    public static let pinnedDetail = "已固定"
    public static let notSelectable = "这个组由内核自动分配，不能手动选择节点。"
    public static let emptyGroup = "这个组里还没有成员。"
    /// groupGone 是二级页还开着、这个组却从内核里消失时的说明：iOS 独有，Web 把节点直接铺在卡片里，没有「进入某个组」这回事。
    public static let groupGone = "这个代理组现在读不到：Clash 可能暂时连不上，或者它已经从配置里去掉了。返回上一页看看。"

    // MARK: 延迟

    public static let delayNever = "未测速"
    public static let delayTimeout = "超时"

    // MARK: 代理组的类型

    public static let kindSelector = "手动选择"
    public static let kindFallback = "故障转移"
    public static let kindURLTest = "自动测速"
    public static let kindLoadBalance = "负载均衡"
    public static let kindRelay = "链式代理"
    public static let kindUnknown = "代理组"

    // MARK: 订阅

    public static let refreshSubscription = "更新订阅"
    /// subscriptionTitle 是订阅这一块的标题：iOS 独有，Web 把订阅的说明和按钮挂在「代理组」标题旁边，没有单独的标题。
    public static let subscriptionTitle = "订阅"
    public static let subscriptionPendingConfigured = "订阅里还没有节点：马上会自动拉取，也可以点「更新订阅」。"
    public static let subscriptionPendingUnconfigured = "订阅里还没有节点：到「系统管理」填订阅地址后会自动拉取。"
    public static let subscriptionNoAddress = "没有填订阅地址，不会自动更新"
    public static let subscriptionNeverPulled = "还没有从订阅地址拉取过，马上会自动拉取"
    public static let subscriptionMissing =
        "「系统管理」里填了订阅地址，但 mihomo 里还没有接入订阅，节点不会更新：在服务器上运行 deploy/clash/enable-subscription.sh，步骤见 docs/clash.md。"

    // MARK: 带参数的写法

    /// updatedAt 是「更新于 09:30:15」：最近一次读到状态的时刻。
    public static func updatedAt(_ clock: String) -> String { "更新于 \(clock)" }

    /// readFailureNote 是读失败的说明：服务器的原话加上「会继续自动重试」。
    public static func readFailureNote(_ failure: String) -> String { failure + willRetry }

    public static func modeNoteUnknown(_ mode: String) -> String { "当前是 \(mode) 模式，这个页面不能切换它。" }

    public static func cumulative(_ size: String) -> String { "累计 \(size)" }

    public static func current(_ node: String) -> String { "当前：\(node)" }

    // MARK: 操作成功的提示

    public static func modeSwitched(_ label: String) -> String { "已切换到\(label)模式" }

    public static func selected(_ node: String) -> String { "已选择「\(node)」" }

    public static func unpinned(_ group: String) -> String { "已取消固定，「\(group)」恢复自动选择" }

    public static func testDone(total: Int, alive: Int) -> String { "测速完成：\(total) 个节点里 \(alive) 个测通" }

    public static func subscriptionUpdated(nodes: Int) -> String { "订阅已更新，现在有 \(nodes) 个节点" }
}
