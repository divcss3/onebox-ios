import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolBackup

/// 夹具 JSON 的形状抄自后端的 `statusBody`、`authView`、`runRecord`；这里证明每个字段都落到对应的属性上。
struct BackupDecodingTests {
    private struct StatusEnvelope: Decodable { let data: BackupStatus }
    private struct AuthorizationEnvelope: Decodable { let data: DeviceAuthorization }

    @Test("默认夹具：配齐、空闲、有三条历史")
    func decodeDefault() throws {
        let status = try Fixture.decode(StatusEnvelope.self, from: "backup/status-default.json").data
        #expect(status.setup == BackupSetup(client: true, passphrase: "ok", authorized: true, authInvalid: false))
        #expect(status.ready)
        #expect(!status.running)
        #expect(status.intervalHours == 12)
        #expect(status.keepCount == 28)
        #expect(status.nextRunAt == "2026-12-09T02:00:00Z")
        #expect(status.authorization == nil)
        #expect(status.warnings.isEmpty)
        #expect(status.history.map(\.id) == ["run-20261208-0200", "run-20261207-1430", "run-20261207-0200"])
        let good = status.history[0]
        #expect(good.trigger == "schedule")
        #expect(good.status == "ok")
        #expect(good.startedAt == "2026-12-08T02:00:00Z")
        #expect(good.finishedAt == "2026-12-08T02:00:12Z")
        #expect(good.dbName == "onebox-20261208T020000Z.db.gz.obx")
        #expect(good.dbBytes == 1_258_291)
        #expect(good.filesUploaded == 3)
        #expect(good.filesSkipped == 120)
        #expect(good.filesFailed == 0)
        #expect(good.filesBytes == 4_718_592)
        #expect(good.pruned == 0)
        #expect(good.error == nil)
    }

    @Test("部分成功与失败的记录带原因，失败的没有数据库名")
    func decodeFailedRuns() throws {
        let history = try Fixture.decode(StatusEnvelope.self, from: "backup/status-default.json").data.history
        #expect(history[1].status == "partial")
        #expect(history[1].trigger == "manual")
        #expect(history[1].filesFailed == 2)
        #expect(history[1].pruned == 1)
        #expect(history[1].error?.contains("没传上去") == true)
        #expect(history[2].status == "failed")
        #expect(history[2].dbName == nil)
        #expect(history[2].dbBytes == nil)
    }

    @Test("正在备份：running 为真、没有下次时间（null 也能读）")
    func decodeRunning() throws {
        let status = try Fixture.decode(StatusEnvelope.self, from: "backup/status-running.json").data
        #expect(status.running)
        #expect(status.nextRunAt == nil)
    }

    @Test("等授权：设备码、网址与过期时间都在")
    func decodeUnauthorized() throws {
        let status = try Fixture.decode(StatusEnvelope.self, from: "backup/status-unauthorized.json").data
        #expect(!status.ready)
        #expect(!status.setup.authorized)
        #expect(status.history.isEmpty)
        let authorization = try #require(status.authorization)
        #expect(authorization.isPending)
        #expect(authorization.userCode == "ABCD-EFGH")
        #expect(authorization.verificationURL == "https://www.google.com/device")
        #expect(authorization.expiresAt == "2026-12-08T09:30:00Z")
    }

    @Test("没配客户端与口令：两项都读成未完成")
    func decodeUnconfigured() throws {
        let status = try Fixture.decode(StatusEnvelope.self, from: "backup/status-unconfigured.json").data
        #expect(!status.setup.client)
        #expect(status.setup.passphrase == "missing")
    }

    @Test("授权被撤销：auth_invalid 为真")
    func decodeRevoked() throws {
        let status = try Fixture.decode(StatusEnvelope.self, from: "backup/status-revoked.json").data
        #expect(status.setup.authInvalid)
        #expect(!status.setup.authorized)
        #expect(status.canDisconnect)
    }

    @Test("设置警告原样读出")
    func decodeWarnings() throws {
        let status = try Fixture.decode(StatusEnvelope.self, from: "backup/status-warnings.json").data
        #expect(status.warnings == ["「备份间隔」应当是 1 到 168 之间的整数，现在填的是「0」，暂按 12 处理"])
    }

    @Test("授权接口的响应是一份进行中的设备码")
    func decodeAuthorizeResponse() throws {
        let authorization = try Fixture.decode(AuthorizationEnvelope.self, from: "backup/authorize.json").data
        #expect(authorization.isPending)
        #expect(authorization.userCode == "WXYZ-2468")
    }

    @Test("服务器以后加了新的结果词，整份状态照样读得出")
    func unknownRunStatusStillDecodes() throws {
        let json = """
            {"id":"r9","trigger":"schedule","status":"throttled","started_at":"2026-12-01T08:00:00Z",
             "finished_at":null,"files_uploaded":0,"files_skipped":0,"files_failed":0,"files_bytes":0,"pruned":0}
            """
        let run = try JSONDecoder().decode(RunRecord.self, from: Data(json.utf8))
        #expect(run.status == "throttled")
        #expect(run.finishedAt == nil)
    }
}
