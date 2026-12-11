import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolSystem

struct SystemAPITests {
    private func settingBody(key: String = "deepseek.model", value: String = "deepseek-chat") -> JSONValue {
        .object([
            "groups": .array([
                .object([
                    "id": .string("deepseek"), "title": .string("DeepSeek"), "description": .string(""),
                    "balance": .bool(false), "test": .bool(false),
                    "settings": .array([
                        .object([
                            "key": .string(key), "label": .string("模型"), "description": .string("说明。"),
                            "kind": .string("text"), "value": .string(value), "default": .string("deepseek-chat"),
                            "options_from": .string(""), "configured": .bool(false), "updated_at": .string(""),
                            "updated_by": .string(""),
                        ])
                    ]),
                ])
            ])
        ])
    }

    /// bodyObject 把请求体当 JSON 对象读出来：键的顺序不是接口契约，比较内容就够了。
    private func bodyObject(_ sent: StubTransport.SentRequest) throws -> [String: Any] {
        let data = try #require(sent.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test("读设置走 GET /api/system/settings")
    func readsSettings() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/system/settings", .ok(settingBody()))
        let payload = try await LiveSystemAPI(client: h.api).settings()
        #expect(payload.groups.map(\.id) == ["deepseek"])
        #expect(payload.groups[0].settings[0].defaultValue == "deepseek-chat")
        #expect(h.transport.requests("GET", "/api/system/settings").count == 1)
    }

    @Test("保存新值走 PUT /api/system/settings，请求体只有 set；回的是设置的新全貌")
    func savesAValue() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/system/settings", .ok(settingBody(value: "deepseek-reasoner")))
        let payload = try await LiveSystemAPI(client: h.api)
            .update(SettingsChange(values: ["deepseek.model": "deepseek-reasoner"]))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.path == "/api/system/settings")
        #expect(sent.header("Content-Type") == "application/json")
        let body = try bodyObject(sent)
        #expect(Set(body.keys) == ["set"])
        #expect(body["set"] as? [String: String] == ["deepseek.model": "deepseek-reasoner"])
        #expect(payload.groups[0].settings[0].value == "deepseek-reasoner")
    }

    @Test("清除走同一个接口，请求体只有 reset")
    func clearsAValue() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/system/settings", .ok(settingBody()))
        _ = try await LiveSystemAPI(client: h.api).update(SettingsChange(resets: ["deepseek.model"]))
        let body = try bodyObject(try #require(h.transport.lastRequest))
        #expect(Set(body.keys) == ["reset"])
        #expect(body["reset"] as? [String] == ["deepseek.model"])
    }

    @Test("保存被拒绝时抛服务器的原话，由输入框下面写出来")
    func saveRefusalCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub(
            "PUT", "/api/system/settings",
            .apiFailure(status: 400, message: "API Key 只能包含英文字母、数字和符号，不能有空格、换行或中文"))
        do {
            _ = try await LiveSystemAPI(client: h.api).update(SettingsChange(values: ["deepseek.api_key": "sk bad"]))
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 400)
            #expect(error.message == "API Key 只能包含英文字母、数字和符号，不能有空格、换行或中文")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("候选项走 GET /api/system/options/:name，名字要编码")
    func readsOptions() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/system/options/openrouter-models",
            .ok(
                .object([
                    "state": .string("ok"),
                    "options": .array([.object(["value": .string("acme/foo:free"), "label": .string("Acme: Foo")])]),
                    "message": .string(""), "checked_at": .string("2026-11-23T10:30:00Z"),
                ])))
        let view = try await LiveSystemAPI(client: h.api).options("openrouter-models")
        #expect(view.options == [OptionChoice(value: "acme/foo:free", label: "Acme: Foo")])
        #expect(h.transport.requests("GET", "/api/system/options/openrouter-models").count == 1)
    }

    @Test("路径里的名字原样编码：斜杠与空格不会漏进路径")
    func namesAreEncoded() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/system/balance/a%2Fb%20c",
            .ok(
                .object([
                    "state": .string("no_key"), "items": .array([]), "message": .string("没填"),
                    "checked_at": .string("2026-11-23T10:30:00Z"),
                ])))
        let view = try await LiveSystemAPI(client: h.api).balance(group: "a/b c")
        #expect(view.state == .noKey)
        #expect(h.transport.lastRequest?.path == "/api/system/balance/a%2Fb%20c")
    }

    @Test("发送测试走 POST /api/system/test/:group，没有请求体")
    func sendsATest() async throws {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/system/test/bark",
            .ok(
                .object([
                    "state": .string("ok"), "message": .string("已发送，请看看手机上收到了没有。"),
                    "checked_at": .string("2026-11-27T10:30:00Z"),
                ])))
        let view = try await LiveSystemAPI(client: h.api).test(group: "bark")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/system/test/bark")
        #expect(sent.body == nil)
        #expect(view.state == .ok)
    }

    // MARK: 成员

    private func membersBody(_ members: [(Int, String, [String])]) -> JSONValue {
        .object([
            "super": .string("me@example.test"),
            "members": .array(
                members.map { id, email, apps in
                    .object([
                        "id": .number(Double(id)), "email": .string(email), "apps": .array(apps.map { .string($0) }),
                        "created_at": .string("2026-12-06T10:00:00Z"),
                    ])
                }),
            "apps": .array([.string("files"), .string("clash")]),
        ])
    }

    @Test("读名单走 GET /api/system/members")
    func readsMembers() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/system/members", .ok(membersBody([(7, "wife@example.test", ["clash"])])))
        let payload = try await LiveSystemAPI(client: h.api).members()
        #expect(payload.superEmail == "me@example.test")
        #expect(payload.members.map(\.email) == ["wife@example.test"])
        #expect(payload.apps == ["files", "clash"])
        #expect(h.transport.requests("GET", "/api/system/members").count == 1)
    }

    @Test("添加走 POST /api/system/members，请求体是邮箱与授权；回的是名单的新全貌")
    func addsAMember() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/system/members", .ok(membersBody([(7, "wife@example.test", ["clash"])])))
        let payload = try await LiveSystemAPI(client: h.api).addMember(email: "wife@example.test", apps: ["clash"])
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/system/members")
        #expect(sent.header("Content-Type") == "application/json")
        let body = try bodyObject(sent)
        #expect(Set(body.keys) == ["email", "apps"])
        #expect(body["email"] as? String == "wife@example.test")
        #expect(body["apps"] as? [String] == ["clash"])
        #expect(payload.members.map(\.id) == [7])
    }

    @Test("授权一个也没有时，请求体里的 apps 是空数组，不是缺省")
    func grantingNothingSendsAnEmptyList() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/system/members", .ok(membersBody([])))
        _ = try await LiveSystemAPI(client: h.api).addMember(email: "wife@example.test", apps: [])
        let body = try bodyObject(try #require(h.transport.lastRequest))
        #expect(body["apps"] as? [String] == [])
    }

    @Test("改授权走 PUT /api/system/members/:id，路径只有编号，请求体只有 apps")
    func replacesTheGrant() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/system/members/7", .ok(membersBody([(7, "wife@example.test", ["files"])])))
        let payload = try await LiveSystemAPI(client: h.api).setMemberApps(id: 7, apps: ["files"])
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.path == "/api/system/members/7")
        let body = try bodyObject(sent)
        #expect(Set(body.keys) == ["apps"])
        #expect(body["apps"] as? [String] == ["files"])
        #expect(payload.members[0].apps == ["files"])
    }

    @Test("删除走 DELETE /api/system/members/:id，没有请求体")
    func removesAMember() async throws {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/system/members/7", .ok(membersBody([])))
        let payload = try await LiveSystemAPI(client: h.api).removeMember(id: 7)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "DELETE")
        #expect(sent.path == "/api/system/members/7")
        #expect(sent.body == nil)
        #expect(payload.members.isEmpty)
    }

    @Test("名单在上游：409 与那句话原样抛出，由页面写成说明")
    func upstreamListIsAnApiError() async {
        let h = APIHarness()
        let words = "成员名单在上游服务器上，请到那边的「系统管理」里管理"
        h.transport.stub("GET", "/api/system/members", .apiFailure(status: 409, message: words))
        do {
            _ = try await LiveSystemAPI(client: h.api).members()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 409)
            #expect(error.message == words)
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("添加被拒绝时抛服务器的原话，由对话框写出来")
    func addRefusalCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("POST", "/api/system/members", .apiFailure(status: 400, message: "这个邮箱已经是成员"))
        do {
            _ = try await LiveSystemAPI(client: h.api).addMember(email: "wife@example.test", apps: [])
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 400)
            #expect(error.message == "这个邮箱已经是成员")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
