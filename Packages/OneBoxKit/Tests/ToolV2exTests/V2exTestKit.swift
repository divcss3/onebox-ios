import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolV2ex

struct V2exEnvelope<Value: Decodable>: Decodable {
    let data: Value
}

func decodeFixture<Value: Decodable>(_ type: Value.Type = Value.self, _ name: String) throws -> Value {
    try Fixture.decode(V2exEnvelope<Value>.self, from: "v2ex/\(name)").data
}

/// TestBox 是主线程测试里跨闭包记数用的小盒子：严格并发下直接捕获并改写局部 var 会被判成共享可变状态。
@MainActor
final class TestBox<Value> {
    var value: Value

    init(_ value: Value) { self.value = value }
}

@MainActor
func v2exContext(api: APIClient = APIHarness().api, toasts: ToastCenter = ToastCenter()) -> ToolContext {
    ToolContext(
        api: api,
        identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
        server: ServerInfo(address: ServerAddress("https://box.example.test")!),
        tools: [], toasts: toasts)
}

@MainActor
func v2exToastMessages(_ toasts: ToastCenter, _ kind: ToastCenter.Kind) -> [String] {
    toasts.toasts.filter { $0.kind == kind }.map(\.message)
}

let v2exNetworkDown = ApiError(status: 0, message: Messages.networkFailure)

func sampleHomeOptions() -> [V2exTab] {
    [
        V2exTab(kind: .home, target: "hot", title: "最热"),
        V2exTab(kind: .home, target: "qna", title: "问与答"),
        V2exTab(kind: .home, target: "tech", title: "技术"),
        V2exTab(kind: .home, target: "apple", title: "Apple"),
    ]
}

func sampleTabsResponse(
    tabs: [V2exTab] = [
        V2exTab(kind: .home, target: "hot", title: "最热"),
        V2exTab(kind: .home, target: "qna", title: "问与答"),
    ]
) -> TabsResponse {
    TabsResponse(tabs: tabs, homeOptions: sampleHomeOptions())
}

let sampleShareTab = V2exTab(kind: .node, target: "share", title: "分享发现")

func sampleTopicSummary(
    id: Int = 101, title: String = "热帖标题", nodeName: String = "programmer", nodeTitle: String = "程序员",
    author: String = "alice", avatarURL: String = "https://cdn.v2ex.com/avatar/a.png", votes: Int = 12,
    replies: Int = 12, lastTouched: Int64 = 1_798_339_800, lastReplyBy: String = "bob"
) -> TopicSummary {
    TopicSummary(
        id: id, title: title, nodeName: nodeName, nodeTitle: nodeTitle, author: author, avatarURL: avatarURL,
        votes: votes, replies: replies, lastTouched: lastTouched, lastReplyBy: lastReplyBy)
}

func sampleFeedResponse(
    kind: V2exTabKind = .home, target: String = "hot", page: Int = 1, hasMore: Bool = false,
    items: [TopicSummary] = [sampleTopicSummary()]
) -> FeedResponse {
    FeedResponse(
        kind: kind, target: target, page: page, hasMore: hasMore, fetchedAt: 1_798_339_810, items: items)
}

func sampleReply(
    id: Int, floor: Int, parentID: Int = 0, author: String = "alice", avatarURL: String = "",
    created: Int64 = 1_798_337_100, thanks: Int = 0, content: String = "回复正文"
) -> TopicReply {
    TopicReply(
        id: id, floor: floor, parentID: parentID, author: author, avatarURL: avatarURL, created: created,
        thanks: thanks, content: content)
}

func sampleTopicDetail(
    id: Int = 101, title: String = "主题详情标题", replies: [TopicReply] = []
) -> TopicDetail {
    TopicDetail(
        id: id, title: title, nodeName: "programmer", nodeTitle: "程序员", author: "alice",
        avatarURL: "https://cdn.v2ex.com/avatar/a.png", created: 1_798_333_800, votes: 7, repliesCount: replies.count,
        lastTouched: 1_798_339_800, lastReplyBy: "dave", content: "正文 **加粗**", replies: replies)
}

func sampleCheckin(
    configured: Bool = true, checkedInToday: Bool = false, state: CheckinState = .idle, message: String = "",
    streakDays: Int = 0, checkedAt: String = ""
) -> CheckinStatus {
    CheckinStatus(
        configured: configured, checkedInToday: checkedInToday, state: state, message: message,
        streakDays: streakDays, checkedAt: checkedAt)
}

/// ScriptedV2exAPI 是按剧本回答的假接口：每个调用都能停在半路（`Hold`），测试据此验迟到的结果与重复点击。
@MainActor
final class ScriptedV2exAPI: V2exAPI {
    struct FeedCall: Equatable {
        let kind: V2exTabKind
        let target: String
        let page: Int
        let refresh: Bool
    }

    var tabsHandler: @MainActor () async throws -> TabsResponse = { sampleTabsResponse() }
    var saveTabsHandler: @MainActor ([V2exTab]) async throws -> TabsResponse = {
        TabsResponse(tabs: $0, homeOptions: sampleHomeOptions())
    }
    var nodesHandler: @MainActor (String) async throws -> NodesResponse = { _ in
        NodesResponse(items: [NodeOption(name: "share", title: "分享发现")])
    }
    var feedHandler: @MainActor (V2exTabKind, String, Int, Bool) async throws -> FeedResponse = {
        kind, target, page, _ in sampleFeedResponse(kind: kind, target: target, page: page, items: [])
    }
    var topicHandler: @MainActor (Int, Bool) async throws -> TopicDetail = { id, _ in
        sampleTopicDetail(id: id)
    }
    var checkinStatusHandler: @MainActor () async throws -> CheckinStatus = { sampleCheckin() }
    var checkinHandler: @MainActor () async throws -> CheckinStatus = {
        sampleCheckin(checkedInToday: true, state: .success, message: "今日已签到", streakDays: 1)
    }

    private(set) var tabsCalls = 0
    private(set) var savedTabs: [[V2exTab]] = []
    private(set) var nodesCalls: [String] = []
    private(set) var feedCalls: [FeedCall] = []
    private(set) var topicCalls: [(id: Int, refresh: Bool)] = []
    private(set) var checkinStatusCalls = 0
    private(set) var checkinCalls = 0

    func tabs() async throws -> TabsResponse {
        tabsCalls += 1
        return try await tabsHandler()
    }

    func saveTabs(_ tabs: [V2exTab]) async throws -> TabsResponse {
        savedTabs.append(tabs)
        return try await saveTabsHandler(tabs)
    }

    func searchNodes(_ query: String) async throws -> NodesResponse {
        nodesCalls.append(query)
        return try await nodesHandler(query)
    }

    func feed(kind: V2exTabKind, target: String, page: Int, refresh: Bool) async throws -> FeedResponse {
        feedCalls.append(FeedCall(kind: kind, target: target, page: page, refresh: refresh))
        return try await feedHandler(kind, target, page, refresh)
    }

    func topic(id: Int, refresh: Bool) async throws -> TopicDetail {
        topicCalls.append((id, refresh))
        return try await topicHandler(id, refresh)
    }

    func checkinStatus() async throws -> CheckinStatus {
        checkinStatusCalls += 1
        return try await checkinStatusHandler()
    }

    func checkin() async throws -> CheckinStatus {
        checkinCalls += 1
        return try await checkinHandler()
    }
}

struct V2exDecodingTests {
    @Test("标签夹具：默认两个标签与完整的首页板块目录")
    func decodeTabs() throws {
        let response = try decodeFixture(TabsResponse.self, "tabs.json")
        #expect(response.tabs.map(\.tabID) == ["hot", "qna"])
        #expect(response.tabs.map(\.title) == ["最热", "问与答"])
        #expect(response.homeOptions.count == 11)
        #expect(response.homeOptions[2] == V2exTab(kind: .home, target: "tech", title: "技术"))
    }

    @Test("带节点标签的夹具：节点标签的 kind、target 与 title 都读到了")
    func decodeNodeTab() throws {
        let response = try decodeFixture(TabsResponse.self, "tabs-node.json")
        #expect(response.tabs.map(\.tabID) == ["hot", "qna", "node:share"])
        #expect(response.tabs.last == V2exTab(kind: .node, target: "share", title: "分享发现"))
    }

    @Test("节点搜索夹具：name 与 title 落到对应属性")
    func decodeNodes() throws {
        let response = try decodeFixture(NodesResponse.self, "nodes.json")
        #expect(response.items.map(\.name) == ["share", "python", "apple", "programmer", "qna"])
        #expect(response.items[0].title == "分享发现")
        let single = try decodeFixture(NodesResponse.self, "nodes-share.json")
        #expect(single.items == [NodeOption(name: "share", title: "分享发现")])
    }

    @Test("最热列表：赞同数、节点、作者、回复数与最后回复时间都读到")
    func decodeHotFeed() throws {
        let response = try decodeFixture(FeedResponse.self, "feed-hot.json")
        #expect(response.kind == .home)
        #expect(response.target == "hot")
        #expect(response.page == 1)
        #expect(!response.hasMore)
        #expect(response.fetchedAt == 1_798_339_810)
        #expect(response.items.count == 3)
        let first = response.items[0]
        #expect(first.id == 1001)
        #expect(first.title == "用 iOS 原生客户端看 V2EX 是什么体验")
        #expect(first.nodeName == "programmer")
        #expect(first.nodeTitle == "程序员")
        #expect(first.author == "alice")
        #expect(first.avatarURL == "https://cdn.v2ex.com/avatar/alice.png")
        #expect(first.votes == 12)
        #expect(first.replies == 7)
        #expect(first.lastTouched == 1_798_339_800)
        #expect(first.lastReplyBy == "frank")
        #expect(response.items[1].votes == 0)
        #expect(response.items[1].avatarURL.isEmpty)
    }

    @Test("节点列表的分页夹具：第一页 has_more 为真，第二页为假且两条都在")
    func decodeNodeFeedPages() throws {
        let first = try decodeFixture(FeedResponse.self, "feed-share-1.json")
        #expect(first.kind == .node)
        #expect(first.target == "share")
        #expect(first.page == 1)
        #expect(first.hasMore)
        #expect(first.items.map(\.id) == [2001, 2002])
        let second = try decodeFixture(FeedResponse.self, "feed-share-2.json")
        #expect(second.page == 2)
        #expect(!second.hasMore)
        #expect(second.items.map(\.id) == [2002, 2003])
    }

    @Test("空列表：items 是空数组而不是 null")
    func decodeEmptyFeed() throws {
        let response = try decodeFixture(FeedResponse.self, "feed-empty.json")
        #expect(response.items.isEmpty)
        #expect(!response.hasMore)
    }

    @Test("主题详情：正文、赞同数、回复数与树形回复的字段都读到")
    func decodeTopic() throws {
        let topic = try decodeFixture(TopicDetail.self, "topic-1001.json")
        #expect(topic.id == 1001)
        #expect(topic.title == "用 iOS 原生客户端看 V2EX 是什么体验")
        #expect(topic.nodeName == "programmer")
        #expect(topic.nodeTitle == "程序员")
        #expect(topic.author == "alice")
        #expect(topic.avatarURL == "https://cdn.v2ex.com/avatar/alice.png")
        #expect(topic.created == 1_798_333_800)
        #expect(topic.votes == 12)
        #expect(topic.repliesCount == 7)
        #expect(topic.lastTouched == 1_798_339_800)
        #expect(topic.lastReplyBy == "alice")
        #expect(topic.content.contains("**加粗**"))
        #expect(topic.content.contains("![V2EX 示例图片](https://cdn.v2ex.com/img/fixture.png)"))
        #expect(topic.replies.count == 7)
        let first = topic.replies[0]
        #expect(first.id == 201)
        #expect(first.floor == 1)
        #expect(first.parentID == 0)
        #expect(first.author == "alice")
        #expect(first.thanks == 0)
        #expect(first.content == "楼主先来，**感谢分享**。")
        let second = topic.replies[1]
        #expect(second.parentID == 201)
        #expect(second.thanks == 4)
        #expect(second.avatarURL == "https://cdn.v2ex.com/avatar/bob.png")
        #expect(topic.replies[5].parentID == 205)
        #expect(topic.replies[5].floor == 6)
    }

    @Test("签到状态：未签、已签、失败与未配置四种夹具的字段都对")
    func decodeCheckin() throws {
        let idle = try decodeFixture(CheckinStatus.self, "checkin-idle.json")
        #expect(idle == sampleCheckin())
        let done = try decodeFixture(CheckinStatus.self, "checkin-ok.json")
        #expect(done.configured)
        #expect(done.checkedInToday)
        #expect(done.state == .success)
        #expect(done.message == "今日已签到，已连续登录 3 天")
        #expect(done.streakDays == 3)
        #expect(done.checkedAt == "2026-12-27T00:05:00Z")
        let failed = try decodeFixture(CheckinStatus.self, "checkin-failed.json")
        #expect(failed.state == .failed)
        #expect(failed.message.contains("A2 Cookie 已失效"))
        #expect(!failed.checkedInToday)
        let unconfigured = try decodeFixture(CheckinStatus.self, "checkin-unconfigured.json")
        #expect(!unconfigured.configured)
        #expect(unconfigured.state == .unconfigured)
        #expect(unconfigured.message.contains("还没有配置 V2EX 的 A2 Cookie"))
    }

    @Test("认不出的签到状态收敛成 unknown，不让整份回应解码失败")
    func unknownCheckinState() throws {
        let data = Data(#"{"configured":true,"state":"paused","checked_in_today":false}"#.utf8)
        let status = try JSONDecoder().decode(CheckinStatus.self, from: data)
        #expect(status.state == .unknown)
        #expect(status.configured)
    }
}
