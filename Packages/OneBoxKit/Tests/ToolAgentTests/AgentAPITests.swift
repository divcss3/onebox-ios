import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 这里只有假传输层：没有任何测试会向真实的 Codex 发消息。
struct AgentAPITests {
    private func body(_ file: String) throws -> String {
        String(decoding: try Fixture.data("agent/\(file)"), as: UTF8.self)
    }

    private func sent(_ h: APIHarness) throws -> StubTransport.SentRequest {
        try #require(h.transport.lastRequest)
    }

    // MARK: 读

    @Test("读状态走 GET /api/agent/status，不带查询串与请求体")
    func readsTheStatus() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/agent/status", .json(try body("status.json")))

        let status = try await LiveAgentAPI(client: h.api).status()

        #expect(status.connected)
        let request = try sent(h)
        #expect(request.method == "GET")
        #expect(request.path == "/api/agent/status")
        #expect(request.query == nil)
        #expect(request.body == nil)
    }

    @Test("读余额与剩余次数各走自己的路径")
    func readsTheAccountFigures() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/agent/balance", .json(try body("balance.json")))
        h.transport.stub("GET", "/api/agent/quota", .json(try body("quota.json")))
        let api = LiveAgentAPI(client: h.api)

        #expect(try await api.balance().total == "18.79")
        #expect(try await api.quota().remaining == 37)
    }

    @Test("读第一页会话不带 before；翻页时游标里的 : 与 | 被编码，原样回给服务器")
    func readsThreadPages() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/agent/threads", .json(try body("threads.json")))
        let api = LiveAgentAPI(client: h.api)

        let first = try await api.threads(before: nil)
        #expect(try sent(h).query == nil)
        #expect(first.threads.count == 4)

        _ = try await api.threads(before: first.nextCursor)
        #expect(try sent(h).query == "before=2026-12-07T09%3A00%3A00Z%7Cfixture-thread-4")
    }

    @Test("打开会话走 GET /api/agent/threads/<id>；会话号按不可信的文本编码，路径里不会多出一段")
    func readsASnapshot() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/agent/threads/fixture-thread-1", .json(try body("snapshot.json")))
        h.transport.stub("GET", "/api/agent/threads/a%2Fb%3Fc", .json(try body("snapshot.json")))
        let api = LiveAgentAPI(client: h.api)

        #expect(try await api.thread(id: "fixture-thread-1").seq == 14)
        _ = try await api.thread(id: "a/b?c")
        let request = try sent(h)
        #expect(request.path == "/api/agent/threads/a%2Fb%3Fc")
        #expect(request.query == nil)
    }

    @Test("读更早的回合走 …/turns?cursor=…")
    func readsEarlierTurns() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/agent/threads/fixture-thread-1/turns", .json(try body("turns-page.json")))

        let page = try await LiveAgentAPI(client: h.api).turns(id: "fixture-thread-1", cursor: "c|1")

        #expect(page.turns.count == 1)
        let request = try sent(h)
        #expect(request.path == "/api/agent/threads/fixture-thread-1/turns")
        #expect(request.query == "cursor=c%7C1")
    }

    @Test("读失败时服务器的原话原样交回，由页面决定说不说")
    func failureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/agent/threads", .apiFailure(status: 500, message: "读取会话列表失败"))
        do {
            _ = try await LiveAgentAPI(client: h.api).threads(before: nil)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 500)
            #expect(error.message == "读取会话列表失败")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("回应的形状不对时是「无法识别的响应」，不是崩溃")
    func malformedReplyIsUnrecognised() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/agent/status", .json(#"{"code":0,"message":"ok","data":{"connected":true}}"#))
        do {
            _ = try await LiveAgentAPI(client: h.api).status()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.message == Messages.unrecognisedResponse)
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    // MARK: 写（只用假传输层）

    @Test("新建会话走 POST /api/agent/threads，请求体是 text、provider、allow_write，键按字母排序")
    func createsAThread() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/agent/threads", .json(try body("thread-created.json")))

        let created = try await LiveAgentAPI(client: h.api).createThread(
            text: "看看磁盘", provider: .openrouter, allowWrite: false)

        #expect(created.turnID == "fixture-turn-new")
        let request = try sent(h)
        #expect(request.method == "POST")
        #expect(request.path == "/api/agent/threads")
        #expect(request.bodyText == #"{"allow_write":false,"provider":"openrouter","text":"看看磁盘"}"#)
    }

    @Test("「允许修改文件」打开时请求体里是 true：每条消息都要明说")
    func theWritePermissionTravelsWithEveryMessage() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/agent/threads", .json(try body("thread-created.json")))
        h.transport.stub("POST", "/api/agent/threads/fixture-thread-1/turns", .json(try body("turn-started.json")))
        let api = LiveAgentAPI(client: h.api)

        _ = try await api.createThread(text: "改一下", provider: .deepseek, allowWrite: true)
        #expect(try sent(h).bodyText == #"{"allow_write":true,"provider":"deepseek","text":"改一下"}"#)

        let started = try await api.startTurn(id: "fixture-thread-1", text: "继续", allowWrite: true)
        #expect(started.turnID == "fixture-turn-next")
        let request = try sent(h)
        #expect(request.path == "/api/agent/threads/fixture-thread-1/turns")
        #expect(request.bodyText == #"{"allow_write":true,"text":"继续"}"#)
    }

    @Test("停止走 POST …/interrupt，没有请求体")
    func interrupts() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/agent/threads/fixture-thread-2/interrupt", .ok())

        try await LiveAgentAPI(client: h.api).interrupt(id: "fixture-thread-2")

        let request = try sent(h)
        #expect(request.method == "POST")
        #expect(request.path == "/api/agent/threads/fixture-thread-2/interrupt")
        #expect(request.body == nil)
    }

    @Test("改名走 PUT /api/agent/threads/<id>，请求体只有 title，回的是改名后的会话")
    func renames() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/agent/threads/fixture-thread-1", .json(try body("thread-renamed.json")))

        let renamed = try await LiveAgentAPI(client: h.api).rename(id: "fixture-thread-1", title: "磁盘占用排查（已改名）")

        #expect(renamed.title == "磁盘占用排查（已改名）")
        let request = try sent(h)
        #expect(request.method == "PUT")
        #expect(request.bodyText == #"{"title":"磁盘占用排查（已改名）"}"#)
    }

    @Test("删除走 DELETE /api/agent/threads/<id>，没有请求体；回应里的 data 是 null")
    func removes() async throws {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/agent/threads/fixture-thread-1", .json(try body("thread-removed.json")))

        try await LiveAgentAPI(client: h.api).remove(id: "fixture-thread-1")

        let request = try sent(h)
        #expect(request.method == "DELETE")
        #expect(request.path == "/api/agent/threads/fixture-thread-1")
        #expect(request.body == nil)
    }

    @Test("发消息被拒时服务器的原话（上一条还没回复完）原样交回")
    func writeFailuresCarryTheServersWords() async throws {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/agent/threads/fixture-thread-1/turns", .json(try body("error-busy.json"), status: 409))
        do {
            _ = try await LiveAgentAPI(client: h.api).startTurn(id: "fixture-thread-1", text: "再来", allowWrite: false)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 409)
            #expect(error.message == "上一条还没回复完，可以先点「停止」")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("Codex 没连上时的 503 也原话交回")
    func theServiceBeingDownIsReportedInItsOwnWords() async throws {
        let h = APIHarness()
        h.transport.stub(
            "DELETE", "/api/agent/threads/fixture-thread-1",
            .json(try body("error-not-connected.json"), status: 503))
        do {
            try await LiveAgentAPI(client: h.api).remove(id: "fixture-thread-1")
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 503)
            #expect(error.message.hasPrefix("没连上 Codex 服务"))
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
