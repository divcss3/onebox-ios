import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// 一个设置项的草稿与服务器状态，逐条对应 Web `SettingField.test.ts`。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SettingFieldModelTests {
    @Test("草稿从服务器给的值开始，去掉首尾空白后知道改没改")
    func draftStartsFromTheSavedValue() {
        let field = SettingFieldModel(setting: modelSaved)
        #expect(field.id == "agent.deepseek_model")
        #expect(field.draft == "deepseek-reasoner")
        field.draft = "  deepseek-chat  "
        #expect(field.trimmed == "deepseek-chat")
    }

    @Test("采用服务器的新状态时不动草稿")
    func adoptDoesNotTouchTheDraft() {
        let field = SettingFieldModel(setting: apiKey)
        field.draft = "sk-typing"
        field.adopt(apiKeySet)
        #expect(field.setting == apiKeySet)
        #expect(field.draft == "sk-typing")
    }
}
