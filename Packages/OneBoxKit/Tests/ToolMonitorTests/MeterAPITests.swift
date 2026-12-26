import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// 机箱与插座每个接口的方法、路径与查询串，与 Web 的 `api.ts` 一致。
struct CaseMeterAPITests {
    @Test("读机箱曲线走 GET /api/monitor/case，只带范围", arguments: CaseRange.allCases)
    func readsTheCaseCurve(range: CaseRange) async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/monitor/case",
            .bytes(try Fixture.data("monitor/case.json"), contentType: "application/json"))
        let history = try await LiveMonitorAPI(client: h.api).caseHistory(range: range)
        #expect(history.sensor.state == "ok")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/monitor/case")
        #expect(sent.query == "range=\(range.rawValue)")
    }

    @Test("读插座状态走 GET /api/meter/status，不带查询串")
    func readsTheMeterStatus() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/meter/status",
            .bytes(try Fixture.data("monitor/meter-status.json"), contentType: "application/json"))
        let status = try await LiveMeterAPI(client: h.api).status(device: .linux)
        #expect(status.clients == 1)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/meter/status")
        #expect(sent.query == nil)
    }

    @Test("整段读功率曲线不带查询串")
    func readsAWholePowerCurve() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/meter/power", .ok(["step": 60, "now": 1000, "points": []]))
        _ = try await LiveMeterAPI(client: h.api).power(since: nil, device: .linux)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/meter/power")
        #expect(sent.query == nil)
    }

    @Test("增量读功率曲线再带 since：已有的最后一个点的时间")
    func readsAnIncrement() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/meter/power", .ok(["step": 60, "now": 2000, "points": []]))
        _ = try await LiveMeterAPI(client: h.api).power(since: 1_796_695_140, device: .linux)
        #expect(try #require(h.transport.lastRequest).query == "since=1796695140")
    }

    @Test("按日读用电量带 by=day；说了月份再带 month")
    func readsDailyUsage() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/meter/usage",
            .ok([
                "by": "day", "month": "2026-11", "from": "2026-01", "to": "2026-12", "today": "2026-12-08", "rows": [],
            ]))
        let api = LiveMeterAPI(client: h.api)
        _ = try await api.usage(by: .day, month: nil, device: .linux)
        #expect(try #require(h.transport.lastRequest).path == "/api/meter/usage")
        #expect(try #require(h.transport.lastRequest).query == "by=day")
        _ = try await api.usage(by: .day, month: "2026-11", device: .linux)
        #expect(try #require(h.transport.lastRequest).query == "by=day&month=2026-11")
    }

    @Test("按月读用电量只带 by=month：「哪个月」没有意义，就算传了也不带")
    func readsMonthlyUsage() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/meter/usage",
            .ok(["by": "month", "month": "", "from": "2026-01", "to": "2026-12", "today": "2026-12-08", "rows": []]))
        let api = LiveMeterAPI(client: h.api)
        _ = try await api.usage(by: .month, month: nil, device: .linux)
        #expect(try #require(h.transport.lastRequest).query == "by=month")
        _ = try await api.usage(by: .month, month: "2026-11", device: .linux)
        #expect(try #require(h.transport.lastRequest).query == "by=month")
    }

    @Test("Windows 插座带 device=windows，Linux 的地址保持原样")
    func readsTheWindowsPlug() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/meter/status",
            .bytes(try Fixture.data("monitor/meter-status.json"), contentType: "application/json"))
        h.transport.stub("GET", "/api/meter/power", .ok(["step": 60, "now": 1000, "points": []]))
        h.transport.stub(
            "GET", "/api/meter/usage",
            .ok([
                "by": "day", "month": "2026-12", "from": "2026-01", "to": "2026-12", "today": "2026-12-08", "rows": [],
            ]))
        let api = LiveMeterAPI(client: h.api)
        _ = try await api.status(device: .windows)
        #expect(try #require(h.transport.lastRequest).query == "device=windows")
        _ = try await api.power(since: nil, device: .windows)
        #expect(try #require(h.transport.lastRequest).query == "device=windows")
        _ = try await api.power(since: 1_796_695_140, device: .windows)
        #expect(try #require(h.transport.lastRequest).query == "since=1796695140&device=windows")
        _ = try await api.usage(by: .day, month: nil, device: .windows)
        #expect(try #require(h.transport.lastRequest).query == "by=day&device=windows")
        _ = try await api.usage(by: .day, month: "2026-12", device: .windows)
        #expect(try #require(h.transport.lastRequest).query == "by=day&month=2026-12&device=windows")
        _ = try await api.usage(by: .month, month: nil, device: .windows)
        #expect(try #require(h.transport.lastRequest).query == "by=month&device=windows")
    }

    @Test("服务器拒绝时抛它的原话，由页面就地展示")
    func carriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/meter/usage",
            .apiFailure(status: 400, message: "month 必须是 2026-01 到 2026-12 之间的月份，写成 YYYY-MM"))
        do {
            _ = try await LiveMeterAPI(client: h.api).usage(by: .day, month: "2020-01", device: .linux)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 400)
            #expect(error.message == "month 必须是 2026-01 到 2026-12 之间的月份，写成 YYYY-MM")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
