import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolSystem

struct SystemAPITests {
    private func settingBody(key: String = "agent.deepseek_model", value: String = "deepseek-chat") -> JSONValue {
        .object([
            "groups": .array([
                .object([
                    "id": .string("agent"), "title": .string("Agent"), "description": .string(""),
                    "balance": .bool(true), "test": .bool(false),
                    "settings": .array([
                        .object([
                            "key": .string(key), "label": .string("DeepSeek 模型"), "description": .string("说明。"),
                            "kind": .string("text"), "value": .string(value), "default": .string("deepseek-chat"),
                            "configured": .bool(false), "updated_at": .string(""),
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
        #expect(payload.groups.map(\.id) == ["agent"])
        #expect(payload.groups[0].settings[0].defaultValue == "deepseek-chat")
        #expect(h.transport.requests("GET", "/api/system/settings").count == 1)
    }

    @Test("保存新值走 PUT /api/system/settings，请求体只有 set；回的是设置的新全貌")
    func savesAValue() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/system/settings", .ok(settingBody(value: "deepseek-reasoner")))
        let payload = try await LiveSystemAPI(client: h.api)
            .update(SettingsChange(values: ["agent.deepseek_model": "deepseek-reasoner"]))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.path == "/api/system/settings")
        #expect(sent.header("Content-Type") == "application/json")
        let body = try bodyObject(sent)
        #expect(Set(body.keys) == ["set"])
        #expect(body["set"] as? [String: String] == ["agent.deepseek_model": "deepseek-reasoner"])
        #expect(payload.groups[0].settings[0].value == "deepseek-reasoner")
    }

    @Test("清除走同一个接口，请求体只有 reset")
    func clearsAValue() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/system/settings", .ok(settingBody()))
        _ = try await LiveSystemAPI(client: h.api).update(SettingsChange(resets: ["agent.deepseek_model"]))
        let body = try bodyObject(try #require(h.transport.lastRequest))
        #expect(Set(body.keys) == ["reset"])
        #expect(body["reset"] as? [String] == ["agent.deepseek_model"])
    }

    @Test("保存被拒绝时抛服务器的原话，由输入框下面写出来")
    func saveRefusalCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub(
            "PUT", "/api/system/settings",
            .apiFailure(status: 400, message: "DeepSeek API Key 只能包含英文字母、数字和符号，不能有空格、换行或中文"))
        do {
            _ = try await LiveSystemAPI(client: h.api).update(
                SettingsChange(values: ["agent.deepseek_api_key": "sk bad"]))
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 400)
            #expect(error.message == "DeepSeek API Key 只能包含英文字母、数字和符号，不能有空格、换行或中文")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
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

    // MARK: 日志

    @Test("读日志走 GET /api/system/logs，筛选条件都在查询串里")
    func readsLogs() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/system/logs",
            .ok(
                .object([
                    "unit": .string("mihomo"), "range": .string("24h"), "lines": .number(500),
                    "keyword": .string("timeout"), "level": .string("error"),
                    "entries": .array([
                        .object([
                            "time": .string("2026-12-22T08:00:00Z"), "unit": .string("mihomo"),
                            "level": .string("error"), "message": .string("boom"),
                        ])
                    ]), "truncated": .bool(false), "checked_at": .string("2026-12-22T08:00:00Z"),
                ])))
        let query = SystemLogsQuery(unit: .mihomo, range: .h24, lines: 500, keyword: " timeout ", level: .error)
        let payload = try await LiveSystemAPI(client: h.api).logs(query)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/system/logs")
        #expect(sent.query == "unit=mihomo&range=24h&lines=500&level=error&keyword=timeout")
        #expect(payload.unit == .mihomo)
        #expect(payload.level == .error)
        #expect(payload.entries.map(\.message) == ["boom"])
        #expect(h.transport.requests("GET", "/api/system/logs").count == 1)
    }

    @Test("日志接口失败时抛服务器的原话，由日志页写在页面里")
    func logsFailureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/system/logs", .apiFailure(status: 502, message: "读取日志失败"))
        do {
            _ = try await LiveSystemAPI(client: h.api).logs(SystemLogsQuery())
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 502)
            #expect(error.message == "读取日志失败")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    // MARK: VPS 线路

    private func vpsBody() -> JSONValue {
        .object([
            "nodes": .array([
                .object([
                    "id": .number(1), "name": .string("日本"), "ip": .string("142.248.137.70"),
                    "proxy_url": .string("socks5://127.0.0.1:1080"),
                    "created_at": .string("2026-12-31T00:00:00Z"), "updated_at": .string("2026-12-31T00:00:00Z"),
                ]),
                .object([
                    "id": .number(2), "name": .string("韩国"), "ip": .string("43.155.211.71"),
                    "proxy_url": .string("socks5://127.0.0.1:1081"),
                    "created_at": .string("2026-12-31T00:00:00Z"), "updated_at": .string("2026-12-31T00:00:00Z"),
                ]),
            ]),
            "ingress_node_id": .number(1), "egress_node_id": .null, "egress_proxy_set": .bool(false),
            "domain": .string("divcss3.bid"),
        ])
    }

    @Test("读 VPS 线路走 GET /api/system/vps")
    func readsVps() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/system/vps", .ok(vpsBody()))
        let payload = try await LiveSystemAPI(client: h.api).vps()
        #expect(payload.nodes.map(\.name) == ["日本", "韩国"])
        #expect(payload.ingressNodeID == 1)
        #expect(payload.egressNodeID == nil)
        #expect(payload.egressProxySet == false)
        #expect(payload.domain == "divcss3.bid")
    }

    @Test("线路增删改与两种切换走各自的路径，请求体用下划线字段")
    func managesVpsNodesAndSwitches() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/system/vps/nodes", .ok(vpsBody()))
        h.transport.stub("PUT", "/api/system/vps/nodes/2", .ok(vpsBody()))
        h.transport.stub("DELETE", "/api/system/vps/nodes/2", .ok(vpsBody()))
        h.transport.stub("POST", "/api/system/vps/ingress", .ok(vpsBody()))
        h.transport.stub("POST", "/api/system/vps/egress", .ok(vpsBody()))
        let api = LiveSystemAPI(client: h.api)
        let input = VpsNodeInput(name: "新加坡", ip: "203.0.113.10", proxyURL: "socks5://127.0.0.1:1082")

        _ = try await api.addVpsNode(input)
        var sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/system/vps/nodes")
        var body = try bodyObject(sent)
        #expect(body["name"] as? String == "新加坡")
        #expect(body["proxy_url"] as? String == "socks5://127.0.0.1:1082")

        _ = try await api.updateVpsNode(id: 2, input)
        sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.path == "/api/system/vps/nodes/2")

        _ = try await api.removeVpsNode(id: 2)
        sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "DELETE")
        #expect(sent.path == "/api/system/vps/nodes/2")
        #expect(sent.body == nil)

        _ = try await api.switchVpsIngress(nodeID: 2)
        sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/system/vps/ingress")
        body = try bodyObject(sent)
        #expect(Set(body.keys) == ["node_id"])
        #expect((body["node_id"] as? NSNumber)?.intValue == 2)

        _ = try await api.switchVpsEgress(nodeID: 1)
        sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/system/vps/egress")
        body = try bodyObject(sent)
        #expect((body["node_id"] as? NSNumber)?.intValue == 1)
    }
}
