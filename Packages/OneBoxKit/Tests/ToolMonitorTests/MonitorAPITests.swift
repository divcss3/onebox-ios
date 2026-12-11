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

    @Test("读进程带排序与条数；没有搜索词就不带 q")
    func readsProcessesWithoutASearch() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/monitor/processes", .ok(["total": 0, "running": 0, "matched": 0, "processes": []]))
        _ = try await LiveMonitorAPI(client: h.api).processes(ProcessQuery(sort: .mem, q: ""), limit: 20)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/monitor/processes")
        #expect(sent.query == "sort=mem&limit=20")
    }

    @Test("搜索词按 encodeURIComponent 的规则编码：空格是 %20，加号是 %2B，& 与 # 不会漏进查询串")
    func encodesTheSearch() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/monitor/processes", .ok(["total": 0, "running": 0, "matched": 0, "processes": []]))
        let api = LiveMonitorAPI(client: h.api)
        _ = try await api.processes(ProcessQuery(sort: .cpu, q: "nginx worker"), limit: 20)
        #expect(try #require(h.transport.lastRequest).query == "sort=cpu&limit=20&q=nginx%20worker")
        _ = try await api.processes(ProcessQuery(sort: .name, q: "c++ & #1"), limit: 5)
        #expect(try #require(h.transport.lastRequest).query == "sort=name&limit=5&q=c%2B%2B%20%26%20%231")
        _ = try await api.processes(ProcessQuery(sort: .pid, q: "进程"), limit: 20)
        #expect(
            try #require(h.transport.lastRequest).query == "sort=pid&limit=20&q=%E8%BF%9B%E7%A8%8B")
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
