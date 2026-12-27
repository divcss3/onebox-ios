import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing
import UIKit

@testable import ToolV2ex

@MainActor
struct V2exAPITests {
    private func json(_ outcomeData: Data, _ type: Any.Type) throws -> Any {
        try JSONSerialization.jsonObject(with: outcomeData)
    }

    @Test("列表走 GET /api/v2ex/feed，查询串的顺序与 Web 一致，刷新时带 refresh=1")
    func feedRequest() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/v2ex/feed",
            .bytes(try Fixture.data("v2ex/feed-hot.json"), contentType: "application/json"))
        let api = LiveV2exAPI(client: h.api)
        let result = try await api.feed(kind: .home, target: "hot", page: 1, refresh: false)
        #expect(result.items.count == 3)
        #expect(result.items[0].votes == 12)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/v2ex/feed")
        #expect(sent.query == "kind=home&target=hot&page=1")

        _ = try await api.feed(kind: .node, target: "share", page: 2, refresh: true)
        #expect(h.transport.lastRequest?.query == "kind=node&target=share&page=2&refresh=1")
    }

    @Test("列表失败时抛服务器信封里的原话")
    func feedFailure() async {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/v2ex/feed", .apiFailure(status: 502, message: "读取 V2EX 列表失败，请稍后重试"))
        let api = LiveV2exAPI(client: h.api)
        do {
            _ = try await api.feed(kind: .home, target: "hot", page: 1, refresh: false)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 502)
            #expect(error.message == "读取 V2EX 列表失败，请稍后重试")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("标签读写走 GET / PUT /api/v2ex/tabs，PUT 的请求体是 {tabs}")
    func tabsRequests() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/v2ex/tabs", .bytes(try Fixture.data("v2ex/tabs.json"), contentType: "application/json"))
        h.transport.stub(
            "PUT", "/api/v2ex/tabs",
            .bytes(try Fixture.data("v2ex/tabs-saved.json"), contentType: "application/json"))
        let api = LiveV2exAPI(client: h.api)
        let tabs = try await api.tabs()
        #expect(tabs.tabs.map(\.tabID) == ["hot", "qna"])
        #expect(h.transport.requests("GET", "/api/v2ex/tabs").count == 1)

        let saved = try await api.saveTabs([sampleShareTab])
        #expect(saved.tabs.last == sampleShareTab)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.path == "/api/v2ex/tabs")
        #expect(sent.header("Content-Type") == "application/json")
        let body = try #require(sent.body)
        let object = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let items = try #require(object["tabs"] as? [[String: String]])
        #expect(items == [["kind": "node", "target": "share", "title": "分享发现"]])
    }

    @Test("节点搜索走 GET /api/v2ex/nodes?q=，查询词做百分号编码")
    func nodesRequest() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/v2ex/nodes",
            .bytes(try Fixture.data("v2ex/nodes-share.json"), contentType: "application/json"))
        let api = LiveV2exAPI(client: h.api)
        let result = try await api.searchNodes("分享")
        #expect(result.items.map(\.name) == ["share"])
        #expect(h.transport.lastRequest?.path == "/api/v2ex/nodes")
        #expect(h.transport.lastRequest?.query == "q=%E5%88%86%E4%BA%AB")
    }

    @Test("主题详情走 GET /api/v2ex/topics/:id，刷新带 refresh=1")
    func topicRequests() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/v2ex/topics/1001",
            .bytes(try Fixture.data("v2ex/topic-1001.json"), contentType: "application/json"))
        let api = LiveV2exAPI(client: h.api)
        let topic = try await api.topic(id: 1001, refresh: false)
        #expect(topic.replies.count == 7)
        #expect(h.transport.lastRequest?.path == "/api/v2ex/topics/1001")
        #expect(h.transport.lastRequest?.query == nil)
        _ = try await api.topic(id: 1001, refresh: true)
        #expect(h.transport.lastRequest?.query == "refresh=1")
    }

    @Test("签到状态走 GET、手动签走 POST /api/v2ex/checkin")
    func checkinRequests() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/v2ex/checkin",
            .bytes(try Fixture.data("v2ex/checkin-idle.json"), contentType: "application/json"))
        h.transport.stub(
            "GET", "/api/v2ex/checkin",
            .bytes(try Fixture.data("v2ex/checkin-ok.json"), contentType: "application/json"))
        h.transport.stub(
            "POST", "/api/v2ex/checkin",
            .bytes(try Fixture.data("v2ex/checkin-ok.json"), contentType: "application/json"))
        let api = LiveV2exAPI(client: h.api)
        let idle = try await api.checkinStatus()
        #expect(idle.state == .idle)
        let done = try await api.checkin()
        #expect(done.checkedInToday)
        #expect(done.streakDays == 3)
        #expect(h.transport.requests("POST", "/api/v2ex/checkin").count == 1)
    }

    @Test("图片经带鉴权头的 APIClient 走 /api/v2ex/image?url=，不交给 AsyncImage 裸链")
    func imageRequestCarriesCredentials() async throws {
        let h = APIHarness(gateToken: "4102444800.gate", sessionToken: "FixtureSession_image")
        h.transport.stub(
            "GET", "/api/v2ex/image",
            .bytes(try Fixture.data("v2ex/avatar.png"), contentType: "image/png"))
        let cache = RemoteImageCache()
        let source = "https://cdn.v2ex.com/avatar/alice.png"
        let query = try #require(V2exImageURL.query(for: source))
        let image = await cache.image(at: "/v2ex/image", query: [query], using: h.api)
        #expect(image != nil)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/v2ex/image")
        #expect(sent.query == "url=https%3A%2F%2Fcdn.v2ex.com%2Favatar%2Falice.png")
        #expect(sent.header("X-Gate-Token") == "4102444800.gate")
        #expect(sent.header("Authorization") == "Bearer FixtureSession_image")
    }
}
