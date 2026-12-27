import Foundation

/// V2exTabKind 是标签的两类来源：V2EX 首页板块或任意节点。
public enum V2exTabKind: String, Codable, Sendable, Equatable {
    case home
    case node
}

/// V2exTab 是页面顶部的一个分类标签，与 Web `types.ts` 的 `V2exTab` 同形。
public struct V2exTab: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let kind: V2exTabKind
    public let target: String
    public let title: String

    public var id: String { tabID }

    /// tabID 是标签在界面与查询里的稳定标识：首页板块用 target，节点加上 `node:` 前缀。
    public var tabID: String {
        kind == .home ? target : "node:\(target)"
    }

    public init(kind: V2exTabKind, target: String, title: String) {
        self.kind = kind
        self.target = target
        self.title = title
    }

    enum CodingKeys: String, CodingKey {
        case kind, target, title
    }

    /// defaultTabs 与 Web 的 `DEFAULT_TABS` 一致：没有保存过自定义标签、或读取失败时用最热与问与答。
    public static let defaultTabs: [V2exTab] = [
        V2exTab(kind: .home, target: "hot", title: "最热"),
        V2exTab(kind: .home, target: "qna", title: "问与答"),
    ]
}

/// TabsResponse 是读取或保存标签后的回应，附带可添加的首页板块目录。
public struct TabsResponse: Decodable, Sendable, Equatable {
    public let tabs: [V2exTab]
    public let homeOptions: [V2exTab]

    public init(tabs: [V2exTab], homeOptions: [V2exTab]) {
        self.tabs = tabs
        self.homeOptions = homeOptions
    }

    enum CodingKeys: String, CodingKey {
        case tabs
        case homeOptions = "home_options"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tabs = try container.decodeIfPresent([V2exTab].self, forKey: .tabs) ?? []
        homeOptions = try container.decodeIfPresent([V2exTab].self, forKey: .homeOptions) ?? []
    }
}

/// SaveTabsRequest 是 `PUT /api/v2ex/tabs` 的请求体。
public struct SaveTabsRequest: Encodable, Sendable, Equatable {
    public let tabs: [V2exTab]

    public init(tabs: [V2exTab]) {
        self.tabs = tabs
    }
}

/// NodeOption 是可以添加为标签的一个 V2EX 节点。
public struct NodeOption: Decodable, Sendable, Equatable, Identifiable {
    public let name: String
    public let title: String

    public var id: String { name }

    public init(name: String, title: String) {
        self.name = name
        self.title = title
    }

    enum CodingKeys: String, CodingKey {
        case name, title
    }
}

/// NodesResponse 是节点搜索的回应。
public struct NodesResponse: Decodable, Sendable, Equatable {
    public let items: [NodeOption]

    public init(items: [NodeOption]) {
        self.items = items
    }

    enum CodingKeys: String, CodingKey {
        case items
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = try container.decodeIfPresent([NodeOption].self, forKey: .items) ?? []
    }
}

/// TopicSummary 是列表里的一条主题。
public struct TopicSummary: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let title: String
    public let nodeName: String
    public let nodeTitle: String
    public let author: String
    public let avatarURL: String
    public let votes: Int
    public let replies: Int
    public let lastTouched: Int64
    public let lastReplyBy: String

    public init(
        id: Int, title: String, nodeName: String, nodeTitle: String, author: String, avatarURL: String,
        votes: Int, replies: Int, lastTouched: Int64, lastReplyBy: String
    ) {
        self.id = id
        self.title = title
        self.nodeName = nodeName
        self.nodeTitle = nodeTitle
        self.author = author
        self.avatarURL = avatarURL
        self.votes = votes
        self.replies = replies
        self.lastTouched = lastTouched
        self.lastReplyBy = lastReplyBy
    }

    enum CodingKeys: String, CodingKey {
        case id, title
        case nodeName = "node_name"
        case nodeTitle = "node_title"
        case author
        case avatarURL = "avatar_url"
        case votes, replies
        case lastTouched = "last_touched"
        case lastReplyBy = "last_reply_by"
    }
}

/// FeedResponse 是列表接口的回应。
public struct FeedResponse: Decodable, Sendable, Equatable {
    public let kind: V2exTabKind
    public let target: String
    public let page: Int
    public let hasMore: Bool
    public let fetchedAt: Int64
    public let items: [TopicSummary]

    public init(
        kind: V2exTabKind, target: String, page: Int, hasMore: Bool, fetchedAt: Int64, items: [TopicSummary]
    ) {
        self.kind = kind
        self.target = target
        self.page = page
        self.hasMore = hasMore
        self.fetchedAt = fetchedAt
        self.items = items
    }

    enum CodingKeys: String, CodingKey {
        case kind, target, page
        case hasMore = "has_more"
        case fetchedAt = "fetched_at"
        case items
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(V2exTabKind.self, forKey: .kind)
        target = try container.decode(String.self, forKey: .target)
        page = try container.decode(Int.self, forKey: .page)
        hasMore = try container.decodeIfPresent(Bool.self, forKey: .hasMore) ?? false
        fetchedAt = try container.decodeIfPresent(Int64.self, forKey: .fetchedAt) ?? 0
        items = try container.decodeIfPresent([TopicSummary].self, forKey: .items) ?? []
    }
}

/// TopicReply 是主题下的一条回复；`parentID` 为 0 表示直接回复主题。
public struct TopicReply: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let floor: Int
    public let parentID: Int
    public let author: String
    public let avatarURL: String
    public let created: Int64
    public let thanks: Int
    public let content: String

    public init(
        id: Int, floor: Int, parentID: Int, author: String, avatarURL: String, created: Int64, thanks: Int,
        content: String
    ) {
        self.id = id
        self.floor = floor
        self.parentID = parentID
        self.author = author
        self.avatarURL = avatarURL
        self.created = created
        self.thanks = thanks
        self.content = content
    }

    enum CodingKeys: String, CodingKey {
        case id, floor
        case parentID = "parent_id"
        case author
        case avatarURL = "avatar_url"
        case created, thanks, content
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        floor = try container.decodeIfPresent(Int.self, forKey: .floor) ?? 0
        parentID = try container.decodeIfPresent(Int.self, forKey: .parentID) ?? 0
        author = try container.decodeIfPresent(String.self, forKey: .author) ?? ""
        avatarURL = try container.decodeIfPresent(String.self, forKey: .avatarURL) ?? ""
        created = try container.decodeIfPresent(Int64.self, forKey: .created) ?? 0
        thanks = try container.decodeIfPresent(Int.self, forKey: .thanks) ?? 0
        content = try container.decodeIfPresent(String.self, forKey: .content) ?? ""
    }
}

/// TopicDetail 是一个主题的详情与全部回复。
public struct TopicDetail: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let title: String
    public let nodeName: String
    public let nodeTitle: String
    public let author: String
    public let avatarURL: String
    public let created: Int64
    public let votes: Int
    public let repliesCount: Int
    public let lastTouched: Int64
    public let lastReplyBy: String
    public let content: String
    public let replies: [TopicReply]

    public init(
        id: Int, title: String, nodeName: String, nodeTitle: String, author: String, avatarURL: String,
        created: Int64, votes: Int, repliesCount: Int, lastTouched: Int64, lastReplyBy: String, content: String,
        replies: [TopicReply]
    ) {
        self.id = id
        self.title = title
        self.nodeName = nodeName
        self.nodeTitle = nodeTitle
        self.author = author
        self.avatarURL = avatarURL
        self.created = created
        self.votes = votes
        self.repliesCount = repliesCount
        self.lastTouched = lastTouched
        self.lastReplyBy = lastReplyBy
        self.content = content
        self.replies = replies
    }

    enum CodingKeys: String, CodingKey {
        case id, title
        case nodeName = "node_name"
        case nodeTitle = "node_title"
        case author
        case avatarURL = "avatar_url"
        case created, votes
        case repliesCount = "replies_count"
        case lastTouched = "last_touched"
        case lastReplyBy = "last_reply_by"
        case content, replies
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        nodeName = try container.decodeIfPresent(String.self, forKey: .nodeName) ?? ""
        nodeTitle = try container.decodeIfPresent(String.self, forKey: .nodeTitle) ?? ""
        author = try container.decodeIfPresent(String.self, forKey: .author) ?? ""
        avatarURL = try container.decodeIfPresent(String.self, forKey: .avatarURL) ?? ""
        created = try container.decodeIfPresent(Int64.self, forKey: .created) ?? 0
        votes = try container.decodeIfPresent(Int.self, forKey: .votes) ?? 0
        repliesCount = try container.decodeIfPresent(Int.self, forKey: .repliesCount) ?? 0
        lastTouched = try container.decodeIfPresent(Int64.self, forKey: .lastTouched) ?? 0
        lastReplyBy = try container.decodeIfPresent(String.self, forKey: .lastReplyBy) ?? ""
        content = try container.decodeIfPresent(String.self, forKey: .content) ?? ""
        replies = try container.decodeIfPresent([TopicReply].self, forKey: .replies) ?? []
    }
}

/// CheckinState 是服务器报的签到状态；认不出的新值当作未开始，不让整份回应读不出来。
public enum CheckinState: Sendable, Equatable {
    case unconfigured
    case idle
    case success
    case already
    case failed
    case unknown

    init(raw: String) {
        switch raw {
        case "unconfigured": self = .unconfigured
        case "idle": self = .idle
        case "success": self = .success
        case "already": self = .already
        case "failed": self = .failed
        default: self = .unknown
        }
    }
}

/// CheckinStatus 是 `GET /api/v2ex/checkin` 与 `POST /api/v2ex/checkin` 的回应。
public struct CheckinStatus: Decodable, Sendable, Equatable {
    public let configured: Bool
    public let checkedInToday: Bool
    public let state: CheckinState
    public let message: String
    public let streakDays: Int
    public let checkedAt: String

    public init(
        configured: Bool, checkedInToday: Bool, state: CheckinState, message: String, streakDays: Int,
        checkedAt: String
    ) {
        self.configured = configured
        self.checkedInToday = checkedInToday
        self.state = state
        self.message = message
        self.streakDays = streakDays
        self.checkedAt = checkedAt
    }

    enum CodingKeys: String, CodingKey {
        case configured
        case checkedInToday = "checked_in_today"
        case state, message
        case streakDays = "streak_days"
        case checkedAt = "checked_at"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        configured = try container.decodeIfPresent(Bool.self, forKey: .configured) ?? false
        checkedInToday = try container.decodeIfPresent(Bool.self, forKey: .checkedInToday) ?? false
        state = CheckinState(raw: try container.decodeIfPresent(String.self, forKey: .state) ?? "")
        message = try container.decodeIfPresent(String.self, forKey: .message) ?? ""
        streakDays = try container.decodeIfPresent(Int.self, forKey: .streakDays) ?? 0
        checkedAt = try container.decodeIfPresent(String.self, forKey: .checkedAt) ?? ""
    }
}
