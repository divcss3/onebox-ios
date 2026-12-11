import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolRewards

/// 每个接口的方法、路径与请求体，与 Web 的 `api.ts` 一致。
struct RewardsAPITests {
    /// bodyObject 把请求体当 JSON 对象读出来：键的顺序不是接口契约，比较内容就够了。
    private func bodyObject(_ sent: StubTransport.SentRequest) throws -> [String: Int] {
        let data = try #require(sent.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Int])
    }

    private func bodyText(_ sent: StubTransport.SentRequest) throws -> String {
        String(decoding: try #require(sent.body), as: UTF8.self)
    }

    @Test("读总览走 GET /api/rewards/overview，并解出整份总览")
    func readsTheOverview() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/rewards/overview",
            .bytes(try Fixture.data("rewards/overview-default.json"), contentType: "application/json"))
        let overview = try await LiveRewardsAPI(client: h.api).overview()
        #expect(overview.accounts.count == 2)
        #expect(overview.service.state == .idle)
        #expect(h.transport.requests("GET", "/api/rewards/overview").count == 1)
    }

    @Test("读总览失败时抛服务器的原话，由界面就地展示")
    func overviewFailureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/rewards/overview", .apiFailure(status: 502, message: "连不上 Rewards 服务，请确认容器正在运行"))
        do {
            _ = try await LiveRewardsAPI(client: h.api).overview()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 502)
            #expect(error.message == "连不上 Rewards 服务，请确认容器正在运行")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("运行全部账号走 POST /api/rewards/run，请求体是空对象")
    func runsEveryAccount() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/rewards/run", .ok(.object(["started": .bool(true)])))
        try await LiveRewardsAPI(client: h.api).run(accountIndex: nil)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/rewards/run")
        #expect(try bodyText(sent) == "{}")
        #expect(sent.header("Content-Type") == "application/json")
    }

    @Test("只运行一个账号：请求体是 {account_index}")
    func runsOneAccount() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/rewards/run", .ok(.object(["started": .bool(true)])))
        try await LiveRewardsAPI(client: h.api).run(accountIndex: 3)
        #expect(try bodyObject(try #require(h.transport.lastRequest)) == ["account_index": 3])
    }

    @Test("服务器拒绝运行时抛 409 与它的原话")
    func runRefusal() async {
        let h = APIHarness()
        h.transport.stub("POST", "/api/rewards/run", .apiFailure(status: 409, message: "账号有还没应用的变更，请先点「应用变更」"))
        do {
            try await LiveRewardsAPI(client: h.api).run(accountIndex: nil)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 409)
            #expect(error.message == "账号有还没应用的变更，请先点「应用变更」")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("停止走 POST /api/rewards/stop，请求体是空对象")
    func stops() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/rewards/stop", .ok(.object(["stopping": .bool(true)])))
        try await LiveRewardsAPI(client: h.api).stop()
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/rewards/stop")
        #expect(try bodyText(sent) == "{}")
    }

    @Test("应用变更走 POST /api/rewards/apply，请求体是空对象")
    func applies() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/rewards/apply", .ok(.object(["restarting": .bool(true)])))
        try await LiveRewardsAPI(client: h.api).apply()
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/rewards/apply")
        #expect(try bodyText(sent) == "{}")
    }

    // MARK: 账号与定时

    /// anyObject 把请求体当任意 JSON 对象读出来，值的类型不限。
    private func anyObject(_ sent: StubTransport.SentRequest) throws -> [String: Any] {
        let data = try #require(sent.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private var storedAccount: JSONValue {
        .object([
            "index": .number(3), "email": .string("carol@example.test"), "has_password": .bool(true),
            "has_totp": .bool(false), "recovery_email": .string(""), "geo_locale": .string("auto"),
            "lang_code": .string("en"),
            "proxy": .object([
                "url": .string(""), "port": .number(0), "username": .string(""), "has_password": .bool(false),
                "http": .bool(false),
            ]),
            "save_fingerprint_desktop": .bool(true), "save_fingerprint_mobile": .bool(false),
            "next_run_at": .string(""),
        ])
    }

    @Test("新增账号走 POST /api/rewards/accounts，只带填了的字段，回来的是存下的账号")
    func createsAnAccount() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/rewards/accounts", .ok(storedAccount))
        let input = AccountInput(
            email: "carol@example.test", password: "FixtureSecret_new", recoveryEmail: "", geoLocale: "auto",
            langCode: "en",
            proxy: ProxyInput(url: ""))
        let account = try await LiveRewardsAPI(client: h.api).createAccount(input)
        #expect(account.index == 3)
        #expect(account.email == "carol@example.test")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/rewards/accounts")
        let body = try anyObject(sent)
        #expect(Set(body.keys) == ["email", "password", "recovery_email", "geo_locale", "lang_code", "proxy"])
        #expect(body["password"] as? String == "FixtureSecret_new")
        #expect((body["proxy"] as? [String: Any])?["url"] as? String == "")
        #expect((body["proxy"] as? [String: Any])?.count == 1)
    }

    @Test("没改的密码类字段不进请求体，清除要明确传空串")
    func omittedMeansUnchangedAndEmptyMeansClear() throws {
        let unchanged = try JSONEncoder().encode(AccountInput(email: "a@example.test"))
        #expect(String(decoding: unchanged, as: UTF8.self) == #"{"email":"a@example.test"}"#)
        let cleared =
            try JSONSerialization.jsonObject(
                with: try JSONEncoder().encode(AccountInput(password: "", totpSecret: ""))) as? [String: String]
        #expect(cleared == ["password": "", "totp_secret": ""])
    }

    @Test("代理的五个字段名与 Web 一致，没填的不带")
    func proxyKeys() throws {
        let full =
            try JSONSerialization.jsonObject(
                with: try JSONEncoder().encode(
                    ProxyInput(url: "http://127.0.0.1", port: 8080, username: "fixture-user", password: "pw")))
            as? [String: Any]
        #expect(Set((full ?? [:]).keys) == ["url", "port", "username", "password"])
        #expect(full?["port"] as? Int == 8080)
        let bare = try JSONEncoder().encode(ProxyInput(url: "http://127.0.0.1", port: 8080, username: ""))
        #expect(!String(decoding: bare, as: UTF8.self).contains("password"))
    }

    @Test("读一个账号的密码类内容走 GET /api/rewards/accounts/<序号>/secrets")
    func readsSecrets() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/rewards/accounts/2/secrets",
            .ok(.object(["password": .string("pw"), "totp_secret": .string("TOTP"), "proxy_password": .string("pp")])))
        let secrets = try await LiveRewardsAPI(client: h.api).accountSecrets(index: 2)
        #expect(secrets == AccountSecrets(password: "pw", totpSecret: "TOTP", proxyPassword: "pp"))
        #expect(h.transport.requests("GET", "/api/rewards/accounts/2/secrets").count == 1)
    }

    @Test("修改账号走 PUT /api/rewards/accounts/<序号>，请求体只有改过的字段")
    func updatesAnAccount() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/rewards/accounts/3", .ok(storedAccount))
        let account = try await LiveRewardsAPI(client: h.api).updateAccount(
            index: 3,
            AccountInput(
                email: "carol@example.test", proxy: ProxyInput(url: "http://127.0.0.1", port: 8080, username: "")))
        #expect(account.index == 3)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.path == "/api/rewards/accounts/3")
        let body = try anyObject(sent)
        #expect(Set(body.keys) == ["email", "proxy"])
        let proxy = try #require(body["proxy"] as? [String: Any])
        #expect(Set(proxy.keys) == ["url", "port", "username"])
    }

    @Test("删除账号走 DELETE /api/rewards/accounts/<序号>")
    func deletesAnAccount() async throws {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/rewards/accounts/2", .ok(.null))
        try await LiveRewardsAPI(client: h.api).deleteAccount(index: 2)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "DELETE")
        #expect(sent.path == "/api/rewards/accounts/2")
    }

    @Test("账号保存失败时抛服务器的原话，由表单写在里面")
    func accountFailureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("POST", "/api/rewards/accounts", .apiFailure(status: 400, message: "邮箱格式不正确"))
        do {
            _ = try await LiveRewardsAPI(client: h.api).createAccount(AccountInput(email: "x"))
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 400)
            #expect(error.message == "邮箱格式不正确")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("开启定时走 PUT /api/rewards/schedule，带开始与结束的整点，回来的是存下的计划")
    func savesAnEnabledSchedule() async throws {
        let h = APIHarness()
        h.transport.stub(
            "PUT", "/api/rewards/schedule",
            .ok(
                .object([
                    "enabled": .bool(true), "start_hour": .number(8), "end_hour": .number(12),
                    "next_at": .string("2026-12-08T10:23:00+08:00"), "legacy_cron": .string(""),
                ])))
        let saved = try await LiveRewardsAPI(client: h.api).saveSchedule(.on(start: 8, end: 12))
        #expect(saved.enabled)
        #expect(saved.startHour == 8)
        #expect(saved.endHour == 12)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.path == "/api/rewards/schedule")
        let body = try anyObject(sent)
        #expect(body["enabled"] as? Bool == true)
        #expect(body["start_hour"] as? Int == 8)
        #expect(body["end_hour"] as? Int == 12)
    }

    @Test("关闭定时的请求体只有 enabled:false，服务器沿用上次的时间段")
    func savesADisabledSchedule() async throws {
        let h = APIHarness()
        h.transport.stub(
            "PUT", "/api/rewards/schedule",
            .ok(
                .object([
                    "enabled": .bool(false), "start_hour": .number(8), "end_hour": .number(12), "next_at": .string(""),
                    "legacy_cron": .string(""),
                ])))
        _ = try await LiveRewardsAPI(client: h.api).saveSchedule(.off)
        #expect(try bodyText(try #require(h.transport.lastRequest)) == #"{"enabled":false}"#)
    }

    // MARK: 日志

    @Test("读日志走 GET /api/rewards/logs?limit=200&level=info，并按服务器给的顺序解出每一条")
    func readsTheLogs() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/rewards/logs",
            .bytes(try Fixture.data("rewards/logs.json"), contentType: "application/json"))
        let logs = try await LiveRewardsAPI(client: h.api).logs()
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/rewards/logs")
        #expect(sent.query == "limit=200&level=info")
        #expect(logs.map(\.id) == [101, 102, 103, 104, 105, 106, 107, 108], "接口从旧到新给，这里不重排")
        #expect(logs[2].level == "warn")
    }

    @Test("读日志失败时抛服务器的原话，由日志页就地展示")
    func logsFailureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/rewards/logs", .apiFailure(status: 502, message: "连不上 Rewards 服务，请确认容器正在运行"))
        do {
            _ = try await LiveRewardsAPI(client: h.api).logs()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 502)
            #expect(error.message == "连不上 Rewards 服务，请确认容器正在运行")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
