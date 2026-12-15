import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// 候选项菜单与加载，逐条对应 Web `SettingField.test.ts` 里与候选项相关的部分。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SettingFieldModelTests {
    private func make(_ item: SettingItem, api: ScriptedSystemAPI = ScriptedSystemAPI()) -> SettingFieldModel {
        SettingFieldModel(setting: item, api: api)
    }

    @Test("取候选项按目录里的名字，菜单第一项是「（未设置）」")
    func loadsChoicesByTheNameInTheCatalogue() async {
        let api = ScriptedSystemAPI(options: [.value(ranking)])
        let field = make(choice, api: api)
        await field.loadChoices()
        #expect(api.optionsCalls == ["openrouter-models"])
        #expect(field.choicesState == .ok)
        #expect(field.menuChoices.map(\.label) == ["（未设置）", "Acme: Foo (free)", "Acme: Bar"])
    }

    @Test("从菜单里选只改草稿")
    func pickingOnlyFillsTheDraft() async {
        let field = make(choiceSaved)
        field.pick("acme/bar")
        #expect(field.draft == "acme/bar")
    }

    @Test("取不到候选项时记下失败态")
    func providerFailure() async {
        let reason = "连不上 OpenRouter，请检查服务器的网络或代理"
        let api = ScriptedSystemAPI(options: [.value(options([], state: .failed, message: reason))])
        let field = make(choice, api: api)
        await field.loadChoices()
        #expect(field.choicesFailed)
        #expect(field.choiceNote == reason)
    }

    @Test("换了 Key 重取：晚到的旧答案不会盖掉新的")
    func lateAnswerNeverLands() async {
        let fresh = options([OptionChoice(value: "new/key-model", label: "New: Key Model")])
        let api = ScriptedSystemAPI(options: [.hold, .value(fresh)])
        let field = make(choice, api: api)
        let old = Task { await field.loadChoices() }
        #expect(await eventually { api.optionsScript.heldCount == 1 })
        await field.loadChoices()
        api.optionsScript.release(with: .success(ranking))
        await old.value
        #expect(field.menuChoices.map(\.label) == ["（未设置）", "New: Key Model"])
    }
}
