import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// 夹具 JSON 的形状抄自后端的 `groupBody`、`balanceView`、`optionsView`、`testView`；这里证明每个字段都落到对应的属性上。
struct SystemDecodingTests {
    private struct Envelope<Value: Decodable & Sendable>: Decodable, Sendable { let data: Value }

    private func decode<Value: Decodable & Sendable>(_ type: Value.Type, _ name: String) throws -> Value {
        try Fixture.decode(Envelope<Value>.self, from: "system/\(name)").data
    }

    private func json<Value: Decodable>(_ type: Value.Type, _ text: String) throws -> Value {
        try JSONDecoder().decode(type, from: Data(text.utf8))
    }

    @Test("默认夹具：十个设置组，顺序就是服务器给的顺序")
    func groupsInTheServersOrder() throws {
        let groups = try decode(SettingsPayload.self, "settings-default.json").groups
        #expect(
            groups.map(\.id) == [
                "deepseek", "openrouter", "backup", "tencent-map", "agent", "clash", "binance", "bark", "vnstat",
                "meter",
            ])
        #expect(groups[0].title == "DeepSeek")
        #expect(groups[3].title == "腾讯地图")
    }

    @Test("组的标记：只有服务商有余额，只有 Bark 能发测试")
    func groupFlags() throws {
        let groups = try decode(SettingsPayload.self, "settings-default.json").groups
        #expect(groups.filter(\.balance).map(\.id) == ["deepseek", "openrouter"])
        #expect(groups.filter(\.test).map(\.id) == ["bark"])
    }

    @Test("设置项的每个字段：键、名称、说明、类型、值、默认值、候选项来源、保存记录")
    func settingFields() throws {
        let groups = try decode(SettingsPayload.self, "settings-default.json").groups
        let apiKey = groups[0].settings[0]
        #expect(apiKey.key == "deepseek.api_key")
        #expect(apiKey.label == "API Key")
        #expect(apiKey.description == "在 DeepSeek 开放平台创建。")
        #expect(apiKey.kind == .secret)
        #expect(apiKey.value == "FixtureSecret_deepseek_api_key")
        #expect(apiKey.defaultValue.isEmpty)
        #expect(apiKey.optionsFrom.isEmpty)
        #expect(apiKey.configured)
        #expect(apiKey.updatedAt == "2026-12-01T08:00:00Z")
        #expect(apiKey.updatedBy == "me@example.test")

        let model = groups[0].settings[1]
        #expect(model.kind == .text)
        #expect(model.value == "deepseek-chat")
        #expect(model.defaultValue == "deepseek-chat")
        #expect(!model.configured)
        #expect(model.updatedAt.isEmpty)
        #expect(model.updatedBy.isEmpty)
    }

    @Test("有候选项来源的项：OpenRouter 的模型")
    func listedSetting() throws {
        let groups = try decode(SettingsPayload.self, "settings-default.json").groups
        let model = try #require(groups[1].settings.last)
        #expect(model.key == "openrouter.model")
        #expect(model.optionsFrom == "openrouter-models")
        #expect(model.isListed)
    }

    @Test("保存过别的值：夹具里的备份间隔是 6，默认是 12")
    func savedOverride() throws {
        let groups = try decode(SettingsPayload.self, "settings-default.json").groups
        let interval = try #require(groups[2].settings.last)
        #expect(interval.key == "backup.interval_hours")
        #expect(interval.value == "6")
        #expect(interval.defaultValue == "12")
        #expect(interval.configured)
        #expect(interval.canRestoreDefault)
    }

    @Test("保存与恢复默认之后的回包：同样的形状，对应那一项变了")
    func afterSaveAndReset() throws {
        let saved = try decode(SettingsPayload.self, "settings-saved.json").groups[0].settings[1]
        #expect(saved.value == "deepseek-reasoner")
        #expect(saved.configured)
        #expect(saved.updatedBy == "me@example.test")

        let reset = try decode(SettingsPayload.self, "settings-reset.json").groups[2].settings.last
        #expect(reset?.value == "12")
        #expect(reset?.configured == false)
    }

    @Test("服务器将来加了不认识的类型：按文本对待，整份设置照样读得出来")
    func unknownKindIsText() throws {
        let item = try json(
            SettingItem.self,
            """
            {"key":"a.b","label":"某项","description":"","kind":"mystery","value":"v","default":"","options_from":"",\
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

    @Test("余额：没填 Key 与没查成")
    func balanceNoKeyAndFailed() throws {
        let noKey = try decode(BalancePayload.self, "balance-openrouter.json")
        #expect(noKey.state == .noKey)
        #expect(noKey.items.isEmpty)
        #expect(noKey.message == "「系统管理」里还没有设置 OpenRouter 的 API Key")

        let failed = try decode(BalancePayload.self, "balance-failed.json")
        #expect(failed.state == .failed)
        #expect(failed.message == "连不上 DeepSeek，请检查服务器的网络或代理")
    }

    @Test("候选项：五项，带降级的说明")
    func options() throws {
        let view = try decode(OptionsPayload.self, "options-openrouter-models.json")
        #expect(view.state == .ok)
        #expect(view.options.count == 5)
        #expect(view.options[0] == OptionChoice(value: "acme/alpha:free", label: "Acme: Alpha (free)"))
        #expect(view.message.contains("未纳入近 7 天调用量"))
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
        let set = try encoder.encode(SettingsChange(values: ["deepseek.model": "x"]))
        #expect(String(decoding: set, as: UTF8.self) == #"{"set":{"deepseek.model":"x"}}"#)
        let reset = try encoder.encode(SettingsChange(resets: ["deepseek.model"]))
        #expect(String(decoding: reset, as: UTF8.self) == #"{"reset":["deepseek.model"]}"#)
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
}
