import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolSystem

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SettingGroupModelTests {
    private func makeGroup(
        _ settings: [SettingItem], api: ScriptedSystemAPI = ScriptedSystemAPI(),
        toasts: ToastCenter = ToastCenter()
    ) -> SettingGroupModel {
        SettingGroupModel(
            group: group("agent", balance: true, settings), api: api, toasts: toasts, onUpdated: { _ in })
    }

    @Test("只提交改过的键：非空走 set，清空或回到默认值走 reset")
    func sendsOnlyChangedKeys() async {
        let api = ScriptedSystemAPI(update: [.value(payloadOf(apiKeySet, model))])
        let group = makeGroup([apiKey, modelSaved], api: api)
        group.field(for: "agent.deepseek_api_key")?.draft = secretValue
        group.field(for: "agent.deepseek_model")?.draft = "deepseek-chat"

        await group.save()

        #expect(
            api.updateCalls == [
                SettingsChange(values: ["agent.deepseek_api_key": secretValue], resets: ["agent.deepseek_model"])
            ])
    }

    @Test("恢复默认只改草稿，不发请求")
    func restoreDefaultsOnlyChangesDrafts() async {
        let api = ScriptedSystemAPI()
        let group = makeGroup([modelSaved], api: api)
        group.field(for: "agent.deepseek_model")?.draft = "other"

        group.restoreDefaults()

        #expect(group.draft(for: "agent.deepseek_model") == "deepseek-chat")
        #expect(api.updateCalls.isEmpty)
    }

    @Test("没有默认值的组：hasDefault 为假，恢复默认按钮不出现")
    func groupWithoutDefaults() {
        let group = makeGroup([apiKey])
        #expect(!group.hasDefault)
        #expect(!group.canRestoreDefault)
    }

    @Test("没改动时不能保存")
    func cannotSaveWhenClean() async {
        let api = ScriptedSystemAPI()
        let group = makeGroup([model], api: api)
        await group.save()
        #expect(api.updateCalls.isEmpty)
    }

    @Test("校验失败：错误落在对应字段，其它草稿不丢")
    func fieldLevelValidationError() async {
        let api = ScriptedSystemAPI(update: [
            .failure(ApiError(status: 400, message: "DeepSeek API Key 只能包含英文字母、数字和符号，不能有空格、换行或中文"))
        ])
        let group = makeGroup([apiKey, model], api: api)
        group.field(for: "agent.deepseek_api_key")?.draft = "sk bad"
        group.field(for: "agent.deepseek_model")?.draft = "deepseek-reasoner"

        await group.save()

        #expect(group.error(for: "agent.deepseek_api_key").contains("API Key"))
        #expect(group.draft(for: "agent.deepseek_model") == "deepseek-reasoner")
    }

    @Test("保存中再点只发一个请求")
    func savesOnceWhilePending() async {
        let api = ScriptedSystemAPI(update: [.hold])
        let group = makeGroup([apiKey], api: api)
        group.field(for: "agent.deepseek_api_key")?.draft = secretValue
        let first = Task { await group.save() }
        #expect(await eventually { api.updateScript.heldCount == 1 })
        await group.save()
        #expect(api.updateCalls.count == 1)
        api.updateScript.release(with: .success(payloadOf(apiKeySet)))
        await first.value
    }
}
