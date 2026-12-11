import Foundation
import OneBoxCore

// 监控页的接口按用处拆成几个小协议：一个视图模型只依赖它用到的那一个，测试里的假接口也只要实现那几个方法。
// 读取全部静默：页面自己就地写失败的原因，每秒弹一次提示只会是噪音。

/// MonitorAPI 是页面主体的两个读取：此刻的读数与历史曲线。
public protocol MonitorAPI: Sendable {
    func snapshot() async throws -> Snapshot
    /// history 读一个范围的历史；`since` 是已有的最后一个点的时间（Unix 秒），给了就只回比它更新的点。
    func history(range: HistoryRange, since: Int?) async throws -> History
}

/// ProcessAPI 是进程表的读取。
public protocol ProcessAPI: Sendable {
    func processes(_ query: ProcessQuery, limit: Int) async throws -> ProcessList
}

/// LiveMonitorAPI 走 `APIClient` 调后端。
public struct LiveMonitorAPI: MonitorAPI, ProcessAPI {
    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func snapshot() async throws -> Snapshot {
        try await client.get("/monitor/snapshot")
    }

    public func history(range: HistoryRange, since: Int?) async throws -> History {
        var query = [URLQueryItem(name: "range", value: range.rawValue)]
        if let since { query.append(URLQueryItem(name: "since", value: String(since))) }
        return try await client.get("/monitor/history", query: query)
    }

    /// processes 的搜索词原样交给 `APIClient`，它按 `encodeURIComponent` 的规则编码（空格是 `%20`、`+` 是 `%2B`）；空串不带 `q`。
    public func processes(_ query: ProcessQuery, limit: Int) async throws -> ProcessList {
        var items = [
            URLQueryItem(name: "sort", value: query.sort.rawValue),
            URLQueryItem(name: "limit", value: String(limit)),
        ]
        if !query.q.isEmpty { items.append(URLQueryItem(name: "q", value: query.q)) }
        return try await client.get("/monitor/processes", query: items)
    }
}
