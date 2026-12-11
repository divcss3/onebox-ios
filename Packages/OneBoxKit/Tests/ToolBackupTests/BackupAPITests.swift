import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBackup

struct BackupAPITests {
    private let statusBody: JSONValue = .object([
        "setup": .object([
            "client": .bool(true), "passphrase": .string("ok"), "authorized": .bool(true), "auth_invalid": .bool(false),
        ]),
        "ready": .bool(true), "running": .bool(false), "interval_hours": .number(12), "keep_count": .number(28),
        "next_run_at": .null, "authorization": .null, "warnings": .array([]), "history": .array([]),
    ])

    @Test("读状态走 GET /api/backup/status")
    func readsStatus() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/backup/status", .ok(statusBody))
        let status = try await LiveBackupAPI(client: h.api).status()
        #expect(status.ready)
        #expect(status.intervalHours == 12)
        #expect(h.transport.requests("GET", "/api/backup/status").count == 1)
    }

    @Test("读状态失败时抛服务器的原话，由界面就地展示")
    func statusFailureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/backup/status", .apiFailure(status: 500, message: "备份服务暂时读不出状态"))
        do {
            _ = try await LiveBackupAPI(client: h.api).status()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 500)
            #expect(error.message == "备份服务暂时读不出状态")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("授权走 POST /api/backup/authorize，请求体与 Web 一样是 {}")
    func authorizes() async throws {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/backup/authorize",
            .ok(
                .object([
                    "state": .string("pending"), "user_code": .string("ABCD-EFGH"),
                    "verification_url": .string("https://www.google.com/device"),
                    "expires_at": .string("2026-12-01T08:30:00Z"),
                ])))
        let authorization = try await LiveBackupAPI(client: h.api).authorize()
        #expect(authorization.isPending)
        #expect(authorization.userCode == "ABCD-EFGH")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.bodyText == "{}")
        #expect(sent.header("Content-Type") == "application/json")
    }

    @Test("没填客户端时授权被拒：409 与服务器的原话")
    func authorizeRefusal() async {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/backup/authorize",
            .apiFailure(status: 409, message: "请先到「系统管理」填写 Google 客户端 ID 和客户端密钥"))
        do {
            _ = try await LiveBackupAPI(client: h.api).authorize()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 409)
            #expect(error.message == "请先到「系统管理」填写 Google 客户端 ID 和客户端密钥")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("断开走 DELETE /api/backup/authorization，响应里的 data 是 null")
    func disconnects() async throws {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/backup/authorization", .ok())
        try await LiveBackupAPI(client: h.api).disconnect()
        #expect(h.transport.requests("DELETE", "/api/backup/authorization").count == 1)
    }

    @Test("立即备份走 POST /api/backup/run，请求体是 {}，响应里的 started 不用读")
    func runs() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/backup/run", .ok(.object(["started": .bool(true)])))
        try await LiveBackupAPI(client: h.api).run()
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/backup/run")
        #expect(sent.bodyText == "{}")
    }

    @Test("已经有一次备份在跑：409 与服务器的原话")
    func runRefusal() async {
        let h = APIHarness()
        h.transport.stub("POST", "/api/backup/run", .apiFailure(status: 409, message: "已经有一次备份在进行"))
        do {
            try await LiveBackupAPI(client: h.api).run()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 409)
            #expect(error.message == "已经有一次备份在进行")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
