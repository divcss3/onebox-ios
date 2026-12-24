import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// 每个接口的方法、路径与查询串，与 Web 的 `api.ts` 一致。
struct MonitorAPITests {
    @Test("读快照走 GET /api/monitor/snapshot，不带查询串")
    func readsTheSnapshot() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/monitor/snapshot",
            .bytes(try Fixture.data("monitor/snapshot.json"), contentType: "application/json"))
        let snapshot = try await LiveMonitorAPI(client: h.api).snapshot()
        #expect(snapshot.host.hostname == "box-demo")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/monitor/snapshot")
        #expect(sent.query == nil)
    }

    @Test("整段读历史只带范围", arguments: HistoryRange.allCases)
    func readsAWholeHistory(range: HistoryRange) async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/monitor/history",
            .ok(["range": .string(range.rawValue), "step": 1, "now": 1000, "points": []]))
        let history = try await LiveMonitorAPI(client: h.api).history(range: range, since: nil)
        #expect(history.range == range.rawValue)
        #expect(try #require(h.transport.lastRequest).query == "range=\(range.rawValue)")
    }

    @Test("增量读历史再带 since：已有的最后一个点的时间")
    func readsAnIncrement() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/monitor/history", .ok(["range": "1h", "step": 10, "now": 2000, "points": []]))
        _ = try await LiveMonitorAPI(client: h.api).history(range: .hour, since: 1990)
        #expect(try #require(h.transport.lastRequest).query == "range=1h&since=1990")
    }

    @Test("503「正在采集第一批数据」抛服务器的原话，由页面就地展示")
    func warmingUpCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/monitor/snapshot", .apiFailure(status: 503, message: "正在采集第一批数据，请稍候"))
        do {
            _ = try await LiveMonitorAPI(client: h.api).snapshot()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 503)
            #expect(error.message == "正在采集第一批数据，请稍候")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
