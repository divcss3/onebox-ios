import Foundation
import OneBoxCore

/// V2exMessages 是 V2EX 页面上固定的中文，与 Web `frontend/web/src/modules/v2ex/` 逐字一致
/// （`scripts/ios-app-strings.test.mjs` 守着）；标了「iOS 独有」的几条除外。
public enum V2exMessages {
    public static let loadingTopic = "正在加载帖子…"
    public static let loadFeedFailed = "无法加载列表"
    public static let loadTopicFailed = "无法加载帖子"
    public static let emptyFeed = "没有帖子"
    public static let manageTabs = "管理标签"
    public static let tabsDescription = "最多 12 个标签；「最热」是默认打开的第一个标签。"
    public static let tabsSaved = "已保存标签"
    public static let currentTabs = "当前标签"
    public static let tabsAtLeastOne = "至少保留一个标签。"
    public static let homeSection = "添加首页板块"
    public static let homeKind = "首页板块"
    public static let noHomeOptions = "没有可添加的首页板块。"
    public static let nodeSection = "添加节点"
    public static let nodeSearchLabel = "搜索节点"
    public static let nodeSearchPlaceholder = "如「分享发现」或 share"
    public static let search = "搜索"
    public static let searchingNodes = "正在搜索节点…"
    public static let noNodes = "没有找到节点。"
    public static let add = "添加"
    public static let added = "已添加"
    public static let tabsMaxed = "最多 12 个标签，已经加满了。"
    public static let cancel = "取消"
    public static let save = "保存"
    public static let checkin = "签到"
    public static let checkinFailed = "签到失败"
    public static let checkinDefault = "今日未签到"
    public static let checkinDone = "今日已签到"
    public static let retry = "重试"
    public static let refresh = "刷新"
    public static let loadMore = "加载更多"
    public static let retryLoadMore = "重试加载更多"
    public static let repliesTitle = "回复"
    public static let noReplies = "还没有回复"
    public static let opBadge = "楼主"
    public static let unknownUser = "未知用户"
    public static let published = "发布"
    public static let votes = "赞同"
    public static let replyCountSuffix = "条回复"
    public static let thanksSuffix = "次感谢"
    public static let lastReply = "最后回复"
    /// imageFallback 是 iOS 独有：图片加载失败时替代 alt 为空的图片，Web 的浏览器会显示损坏图标与 alt。
    public static let imageFallback = "图片"
    /// imageFailed 是 iOS 独有：代理图片加载失败时就地写一句，Web 的浏览器显示损坏的图片。
    public static let imageFailed = "图片加载失败"
    /// openTopicHint 是 iOS 独有：Web 的卡片是链接，读屏会说明它能打开主题；iOS 也用无障碍提示补上。
    public static let openTopicHint = "打开主题"

    /// replyDepthValue 是 iOS 独有：Web 的嵌套只看缩进，iOS 读屏补一句这层有多深。
    public static func replyDepthValue(_ depth: Int) -> String { "第 \(depth) 层" }
    /// floorMark 是楼层号的显示写法。
    public static func floorMark(_ floor: Int) -> String { "#\(floor)" }

    public static func nodeKind(_ target: String) -> String { "节点 · \(target)" }
    public static func moveUpLabel(_ title: String) -> String { "上移 \(title)" }
    public static func moveDownLabel(_ title: String) -> String { "下移 \(title)" }
    public static func removeLabel(_ title: String) -> String { "移除 \(title)" }
    public static func addNodeLabel(_ title: String) -> String { "添加节点 \(title)" }
    public static func repliesCountLine(_ count: Int) -> String { "\(count) 条" }
    public static func topicSummary(_ item: TopicSummary, now: Date = Date()) -> String {
        var parts: [String] = [item.title]
        let node = item.nodeTitle.isEmpty ? item.nodeName : item.nodeTitle
        if !node.isEmpty { parts.append(node) }
        parts.append(item.author.isEmpty ? unknownUser : item.author)
        if item.votes > 0 { parts.append("\(item.votes) \(votes)") }
        parts.append("\(item.replies) \(replyCountSuffix)")
        if item.lastTouched > 0 {
            let relative = V2exFormat.relativeTime(item.lastTouched, now: now)
            let absolute = V2exFormat.absoluteTime(item.lastTouched)
            parts.append("\(lastReply) \(relative)（\(absolute)）")
        }
        if !item.lastReplyBy.isEmpty { parts.append("\(lastReply) \(item.lastReplyBy)") }
        return parts.joined(separator: "，")
    }
}
