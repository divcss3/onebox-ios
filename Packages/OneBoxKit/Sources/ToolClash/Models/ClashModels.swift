import Foundation

/// ClashMode 是页面能切换的三种模式；内核还有别的模式（如 `script`），页面认不得，也不让切。
public enum ClashMode: String, Sendable, CaseIterable {
    case rule, global, direct
}

/// ClashNode 是代理组里的一个成员：节点、内置出站（DIRECT、REJECT），或另一个代理组。
public struct ClashNode: Codable, Sendable, Equatable, Identifiable {
    public let name: String
    /// type 是内核报的类型（Vless、Trojan、Fallback……），内核没给时为空。
    public let type: String
    /// delay 是最近一次测速的毫秒数；0 表示最近一次失败，-1 表示从没测过。
    public let delay: Int

    /// id 是名字：同一个组里的成员名不重复。
    public var id: String { name }

    enum CodingKeys: String, CodingKey {
        case name, type, delay
    }
}

/// ClashGroup 是一个代理组。
public struct ClashGroup: Codable, Sendable, Equatable, Identifiable {
    public let name: String
    /// type 是 Selector、Fallback、URLTest、LoadBalance……内核原样报的类型。
    public let type: String
    /// now 是此刻实际在用的节点。
    public let now: String
    /// fixed 是被手动钉住的节点（Fallback 与 URLTest 组），空表示自动。
    public let fixed: String
    /// selectable 表示内核是否接受在这个组里手动选节点。
    public let selectable: Bool
    public let nodes: [ClashNode]

    /// id 是名字：代理组的名字全局不重复（选节点的接口也是按名字找组）。
    public var id: String { name }

    enum CodingKeys: String, CodingKey {
        case name, type, now, fixed, selectable, nodes
    }
}

/// ClashTraffic 是内核启动以来的累计流量；速率由页面用相邻两次的差算出。
public struct ClashTraffic: Codable, Sendable, Equatable {
    public let uploadTotal: Int64
    public let downloadTotal: Int64
    public let connections: Int
    /// at 是服务器读到这组数字的时刻，毫秒时间戳：用服务器的时钟，手机的时钟可能不准。
    public let at: Int64

    enum CodingKeys: String, CodingKey {
        case connections, at
        case uploadTotal = "upload_total"
        case downloadTotal = "download_total"
    }
}

/// ClashSubscription 是订阅的状态：OneBox 按「系统管理」里的订阅地址定时拉取，写成文件交给 mihomo 的订阅源。
public struct ClashSubscription: Codable, Sendable, Equatable {
    /// configured 表示「系统管理」里填了订阅地址。
    public let configured: Bool
    /// provider 表示 mihomo 里有名为 subscription 的订阅源（部署脚本接入的）。
    public let provider: Bool
    /// nodes 是订阅源此刻有几个节点，只在 `provider` 为真时有意义。
    public let nodes: Int
    /// pending 表示订阅源里还没有真节点：只有占位节点，或者是空的。
    public let pending: Bool
    /// updatedAt 是最近一次成功拉取的时刻（RFC 3339），从没拉取过为空串。
    public let updatedAt: String
    /// intervalHours 是自动更新的间隔，小时。
    public let intervalHours: Int
    /// error 是最近一次更新失败的原因，成功后为空；服务器写好的中文，可以直接展示。
    public let error: String
    /// warning 是设置里需要管理员留意的事，比如间隔不合法；可以直接展示。
    public let warning: String

    enum CodingKeys: String, CodingKey {
        case configured, provider, nodes, pending, error, warning
        case updatedAt = "updated_at"
        case intervalHours = "interval_hours"
    }
}

/// ClashState 是 `GET /api/clash/state` 的全部内容；连不上 Clash 也是 200，用 `online` 与 `problem` 说明。
public struct ClashState: Codable, Sendable, Equatable {
    /// online 为假时只有 `problem`、`message` 和（地址合法时的）`controller` 有意义。
    public let online: Bool
    /// problem 是连不上或用不了的原因：空串、`invalid_url`、`unauthorized`、`unreachable`、`failed`；
    /// 服务器日后加了新的也不能让整份状态读不出来，所以按字符串收，展示时再翻译。
    public let problem: String
    /// message 是服务器写好的中文说明，可以直接展示。
    public let message: String
    public let controller: String
    public let version: String
    /// mode 是内核当前的模式：`ClashMode` 的某个值，或页面不认识的别的模式。
    public let mode: String
    public let mixedPort: Int
    public let httpPort: Int
    public let socksPort: Int
    /// traffic 在流量读不到时为 nil，其余数据照常。
    public let traffic: ClashTraffic?
    public let groups: [ClashGroup]
    public let subscription: ClashSubscription

    enum CodingKeys: String, CodingKey {
        case online, problem, message, controller, version, mode, traffic, groups, subscription
        case mixedPort = "mixed_port"
        case httpPort = "http_port"
        case socksPort = "socks_port"
    }
}

/// ClashTestResult 是给一个组测速的结果；各节点的延迟要到下一次读状态时才看得到。
public struct ClashTestResult: Codable, Sendable, Equatable {
    /// total 是这个组里有几个成员。
    public let total: Int
    /// alive 是其中几个这次测通了。
    public let alive: Int

    enum CodingKeys: String, CodingKey {
        case total, alive
    }
}

/// ClashSubscriptionResult 是「更新订阅」的结果。
public struct ClashSubscriptionResult: Codable, Sendable, Equatable {
    /// nodes 是这次拉到的订阅里有几个节点。
    public let nodes: Int
    /// updatedAt 是更新完成的时刻（RFC 3339）。
    public let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case nodes
        case updatedAt = "updated_at"
    }
}
