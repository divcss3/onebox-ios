import Foundation
import OneBoxCore

/// V2exAPI 是 V2EX 接口的封装，便于测试里替换。
public protocol V2exAPI: Sendable {
    func tabs() async throws -> TabsResponse
    func saveTabs(_ tabs: [V2exTab]) async throws -> TabsResponse
    func searchNodes(_ query: String) async throws -> NodesResponse
    func feed(kind: V2exTabKind, target: String, page: Int, refresh: Bool) async throws -> FeedResponse
    func topic(id: Int, refresh: Bool) async throws -> TopicDetail
    func checkinStatus() async throws -> CheckinStatus
    func checkin() async throws -> CheckinStatus
}

/// LiveV2exAPI 走 `APIClient` 调后端 `/api/v2ex/*`，路径与查询参数与 Web 的 `api.ts` 一致。
public struct LiveV2exAPI: V2exAPI {
    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func tabs() async throws -> TabsResponse {
        try await client.get("/v2ex/tabs")
    }

    public func saveTabs(_ tabs: [V2exTab]) async throws -> TabsResponse {
        try await client.put("/v2ex/tabs", body: try .json(SaveTabsRequest(tabs: tabs)))
    }

    public func searchNodes(_ query: String) async throws -> NodesResponse {
        try await client.get("/v2ex/nodes", query: [URLQueryItem(name: "q", value: query)])
    }

    public func feed(kind: V2exTabKind, target: String, page: Int, refresh: Bool) async throws -> FeedResponse {
        var query = [
            URLQueryItem(name: "kind", value: kind.rawValue),
            URLQueryItem(name: "target", value: target),
            URLQueryItem(name: "page", value: String(page)),
        ]
        if refresh { query.append(URLQueryItem(name: "refresh", value: "1")) }
        return try await client.get("/v2ex/feed", query: query)
    }

    public func topic(id: Int, refresh: Bool) async throws -> TopicDetail {
        let query = refresh ? [URLQueryItem(name: "refresh", value: "1")] : []
        return try await client.get("/v2ex/topics/\(id)", query: query)
    }

    public func checkinStatus() async throws -> CheckinStatus {
        try await client.get("/v2ex/checkin")
    }

    public func checkin() async throws -> CheckinStatus {
        try await client.post("/v2ex/checkin")
    }
}
