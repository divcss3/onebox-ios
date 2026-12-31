import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// 夹具 JSON 的形状抄自后端的 `groupBody`、`balanceView`、`testView`；这里证明每个字段都落到对应的属性上。
struct SystemDecodingTests {
    private struct Envelope<Value: Decodable & Sendable>: Decodable, Sendable { let data: Value }

    private func decode<Value: Decodable & Sendable>(_ type: Value.Type, _ name: String) throws -> Value {
        try Fixture.decode(Envelope<Value>.self, from: "system/\(name)").data
    }

    private func json<Value: Decodable>(_ type: Value.Type, _ text: String) throws -> Value {
        try JSONDecoder().decode(type, from: Data(text.utf8))
    }

    @Test("默认夹具：七个设置组，顺序就是服务器给的顺序")
    func groupsInTheServersOrder() throws {
        let groups = try decode(SettingsPayload.self, "settings-default.json").groups
        #expect(
            groups.map(\.id) == [
                "backup", "tencent-map", "agent", "clash", "binance", "bark", "meter",
            ])
        #expect(groups[0].title == "异地备份")
        #expect(groups[2].title == "Agent")
    }

    @Test("组的标记：只有 Agent 带余额，只有 Bark 能发测试")
    func groupFlags() throws {
        let groups = try decode(SettingsPayload.self, "settings-default.json").groups
        #expect(groups.filter(\.balance).map(\.id) == ["agent"])
        #expect(groups.filter(\.test).map(\.id) == ["bark"])
    }

    @Test("设置项的每个字段：键、名称、说明、类型、值、默认值、保存记录")
    func settingFields() throws {
        let groups = try decode(SettingsPayload.self, "settings-default.json").groups
        let agent = try #require(groups.first { $0.id == "agent" })
        let apiKey = agent.settings[0]
        #expect(apiKey.key == "agent.deepseek_api_key")
        #expect(apiKey.label == "DeepSeek API Key")
        #expect(apiKey.description == "在 DeepSeek 开放平台创建。")
        #expect(apiKey.kind == .secret)
        #expect(apiKey.value == "FixtureSecret_deepseek_api_key")
        #expect(apiKey.defaultValue.isEmpty)
        #expect(apiKey.configured)
        #expect(apiKey.updatedAt == "2026-12-01T08:00:00Z")
        #expect(apiKey.updatedBy == "me@example.test")

        let model = agent.settings[1]
        #expect(model.key == "agent.deepseek_model")
        #expect(model.kind == .text)
        #expect(model.value == "deepseek-chat")
        #expect(model.defaultValue == "deepseek-chat")
        #expect(!model.configured)
        #expect(model.updatedAt.isEmpty)
        #expect(model.updatedBy.isEmpty)
        #expect(
            agent.settings.map(\.key) == [
                "agent.deepseek_api_key", "agent.deepseek_model", "agent.workdir", "agent.holiday_url",
            ])
    }

    @Test("保存过别的值：夹具里的备份间隔是 6，默认是 12")
    func savedOverride() throws {
        let groups = try decode(SettingsPayload.self, "settings-default.json").groups
        let interval = try #require(groups[0].settings.last)
        #expect(interval.key == "backup.interval_hours")
        #expect(interval.value == "6")
        #expect(interval.defaultValue == "12")
        #expect(interval.configured)
    }

    @Test("保存与恢复默认之后的回包：同样的形状，对应那一项变了")
    func afterSaveAndReset() throws {
        let savedGroups = try decode(SettingsPayload.self, "settings-saved.json").groups
        let saved = try #require(savedGroups.first { $0.id == "agent" }?.settings[1])
        #expect(saved.value == "deepseek-reasoner")
        #expect(saved.configured)
        #expect(saved.updatedBy == "me@example.test")

        let resetGroups = try decode(SettingsPayload.self, "settings-reset.json").groups
        let reset = try #require(resetGroups.first { $0.id == "backup" }?.settings.last)
        #expect(reset.value == "12")
        #expect(reset.configured == false)
    }

    @Test("VPS 线路：两条线路、当前入口与是否自定义出口都按字段读出来")
    func vpsPayload() throws {
        let view = try decode(VpsPayload.self, "vps.json")
        #expect(view.nodes.map(\.name) == ["日本", "韩国"])
        #expect(view.nodes[1].id == 2)
        #expect(view.nodes[1].ip == "43.155.211.71")
        #expect(view.nodes[1].proxyURL == "socks5://127.0.0.1:1081")
        #expect(view.nodes[1].createdAt == "2026-12-31T00:00:00Z")
        #expect(view.nodes[1].updatedAt == "2026-12-31T00:00:00Z")
        #expect(view.ingressNodeID == 1)
        #expect(view.egressNodeID == nil)
        #expect(view.egressProxySet == false)
        #expect(view.domain == "divcss3.bid")
    }

    @Test("服务器将来加了不认识的类型：按文本对待，整份设置照样读得出来")
    func unknownKindIsText() throws {
        let item = try json(
            SettingItem.self,
            """
            {"key":"a.b","label":"某项","description":"","kind":"mystery","value":"v","default":"",\
            "configured":false,"updated_at":"","updated_by":""}
            """)
        #expect(item.kind == .text)
    }

    @Test("余额：三项数字，查到了")
    func balanceOK() throws {
        let view = try decode(BalancePayload.self, "balance-deepseek.json")
        #expect(view.state == .ok)
        #expect(view.items.map(\.label) == ["总余额", "充值", "赠送"])
        #expect(view.items.map(\.value) == ["¥12.34", "¥10.00", "¥2.34"])
        #expect(view.message.isEmpty)
        #expect(view.checkedAt == "2026-12-08T03:30:00Z")
    }

    @Test("余额：没查成")
    func balanceFailed() throws {
        let failed = try decode(BalancePayload.self, "balance-failed.json")
        #expect(failed.state == .failed)
        #expect(failed.message == "连不上 DeepSeek，请检查服务器的网络或代理")
    }

    @Test("发送测试：已发出")
    func testResult() throws {
        let view = try decode(TestPayload.self, "test-bark.json")
        #expect(view.state == .ok)
        #expect(view.message == "已发送，请看看手机上收到了没有。")
        #expect(view.checkedAt == "2026-12-08T03:30:00Z")
    }

    @Test("服务器将来加了不认识的状态：按没查成对待，不当成功")
    func unknownLookupStateIsFailure() throws {
        let view = try json(
            TestPayload.self, #"{"state":"partial","message":"说明","checked_at":"2026-12-08T03:30:00Z"}"#)
        #expect(view.state == .failed)
    }

    @Test("请求体只带写到的那一边：保存只有 set，清除只有 reset")
    func changeBodyOnlyHasWhatWasWritten() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let set = try encoder.encode(SettingsChange(values: ["agent.deepseek_model": "x"]))
        #expect(String(decoding: set, as: UTF8.self) == #"{"set":{"agent.deepseek_model":"x"}}"#)
        let reset = try encoder.encode(SettingsChange(resets: ["agent.deepseek_model"]))
        #expect(String(decoding: reset, as: UTF8.self) == #"{"reset":["agent.deepseek_model"]}"#)
    }

    // MARK: 成员

    @Test("成员名单：超管的邮箱、三个成员、服务器说能授权的应用")
    func membersDefault() throws {
        let payload = try decode(MembersPayload.self, "members-default.json")
        #expect(payload.superEmail == "me@example.test")
        #expect(payload.members.map(\.id) == [7, 9, 12])
        #expect(payload.members.map(\.email) == ["wife@example.test", "kid@example.test", "guest@example.test"])
        #expect(payload.apps.first == "files")
        #expect(payload.apps.contains("exif"))
    }

    @Test("成员的每个字段：编号、邮箱、授权、添加时间；一个也没授权是空数组")
    func memberFields() throws {
        let members = try decode(MembersPayload.self, "members-default.json").members
        #expect(members[0].apps == ["clash", "fund"])
        #expect(members[0].createdAt == "2026-12-06T10:00:00Z")
        #expect(members[1].apps.isEmpty)
        #expect(members[2].apps == ["exif", "files"], "服务器记着的授权原样读出来，包括这个 App 没有页面的")
    }

    @Test("还没有成员：名单是空的，超管仍在")
    func membersEmpty() throws {
        let payload = try decode(MembersPayload.self, "members-empty.json")
        #expect(payload.superEmail == "me@example.test")
        #expect(payload.members.isEmpty)
    }

    @Test("添加、改授权、删除之后的回包：同样的形状，名单变了")
    func afterEachModification() throws {
        let added = try decode(MembersPayload.self, "member-added.json").members
        #expect(added.last?.email == "new@example.test")
        #expect(added.last?.apps == ["files"])

        let saved = try decode(MembersPayload.self, "member-saved.json").members
        #expect(saved.first?.apps == ["clash"])

        let removed = try decode(MembersPayload.self, "member-removed.json").members
        #expect(removed.map(\.id) == [9, 12])
    }

    // MARK: 日志

    @Test("日志默认夹具：条件回显、五条最新的在前、没有截断")
    func logsDefault() throws {
        let payload = try decode(SystemLogsPayload.self, "logs-default.json")
        #expect(payload.unit == .onebox)
        #expect(payload.range == .h1)
        #expect(payload.lines == SystemLogs.defaultLines)
        #expect(payload.keyword.isEmpty)
        #expect(payload.level == .all)
        #expect(payload.truncated == false)
        #expect(payload.checkedAt == "2026-12-22T08:00:00Z")
        #expect(payload.entries.count == 5)
        #expect(payload.entries.map(\.level) == [.error, .warn, .info, .info, .info])
        #expect(payload.entries[0].message == "auth: request failed, password=***")
        #expect(payload.entries[1].message == "auth: sending the sign-in code is slow")
        #expect(payload.entries[4].time == "2026-12-22T07:58:00Z")
        #expect(payload.entries[4].unit == "onebox")
    }

    @Test("日志空夹具：entries 是空数组，不是失败")
    func logsEmpty() throws {
        let payload = try decode(SystemLogsPayload.self, "logs-empty.json")
        #expect(payload.entries.isEmpty)
        #expect(!payload.truncated)
    }

    @Test("日志截断夹具：truncated 落到属性上")
    func logsTruncated() throws {
        let payload = try decode(SystemLogsPayload.self, "logs-truncated.json")
        #expect(payload.truncated)
        #expect(payload.entries.count == 1)
        #expect(payload.entries[0].level == .warn)
    }

    @Test("日志的服务、时间、级别与行数枚举按白名单字符串解码")
    func logsFilters() throws {
        let payload = try decode(SystemLogsPayload.self, "logs-mihomo.json")
        #expect(payload.unit == .mihomo)
        #expect(payload.entries.first?.unit == "mihomo")
        #expect(payload.entries.first?.message == "match DomainSuffix(live.com) using DIRECT")
        let query = SystemLogsQuery(unit: .mihomo, range: .h24, lines: 1000, keyword: "  timeout  ", level: .error)
        #expect(
            query.queryItems.map { "\($0.name)=\($0.value ?? "")" } == [
                "unit=mihomo", "range=24h", "lines=1000", "level=error", "keyword=timeout",
            ])
        let plain = SystemLogsQuery()
        #expect(plain.queryItems.map(\.name) == ["unit", "range", "lines", "level"])
        #expect(plain.queryItems.map { $0.value ?? "" } == ["onebox", "1h", "200", "all"])
    }

    @Test("服务器将来加了不认识的级别与服务：按默认值读得出来，不整份失败")
    func unknownLogValuesFallBack() throws {
        let entry = try json(
            SystemLogEntry.self,
            #"{"time":"2026-12-22T08:00:00Z","unit":"onebox","level":"mystery","message":"hi"}"#)
        #expect(entry.level == .info)
        let payload = try json(
            SystemLogsPayload.self,
            #"{"unit":"mystery","range":"7d","lines":1,"keyword":"","level":"mystery","entries":[],"truncated":false,"checked_at":""}"#
        )
        #expect(payload.unit == .onebox)
        #expect(payload.range == .h1)
        #expect(payload.level == .all)
    }

    @Test("日志行的写法：读者时区到秒、服务、级别与内容；读屏词只在错误与警告时补")
    func logLinePresentation() {
        let entry = logEntry("2026-12-22T08:00:00Z", unit: "mihomo", level: .error, message: "failed")
        let zone = TimeZone(secondsFromGMT: 8 * 3600)!
        #expect(SystemLogsPresentation.timestamp(entry.time, timeZone: zone) == "2026-12-22 16:00:00")
        #expect(SystemLogsPresentation.line(entry, timeZone: zone) == "2026-12-22 16:00:00 [mihomo] ERROR failed")
        #expect(SystemLogsPresentation.levelWord(.error) == "错误")
        #expect(SystemLogsPresentation.levelWord(.warn) == "警告")
        #expect(SystemLogsPresentation.levelWord(.info) == nil)
        #expect(
            SystemLogsPresentation.copyText(
                [entry, logEntry("2026-12-22T07:00:00Z", level: .warn, message: "slow")], timeZone: zone)
                == "2026-12-22 16:00:00 [mihomo] ERROR failed\n2026-12-22 15:00:00 [onebox] WARN slow")
    }
}
