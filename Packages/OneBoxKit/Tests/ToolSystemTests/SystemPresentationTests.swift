import Foundation
import Testing

@testable import ToolSystem

struct SystemPresentationTests {
    @Test("设置组的图标")
    func groupSymbols() {
        #expect(GroupSymbol.name(for: "deepseek") == "sparkles")
        #expect(GroupSymbol.name(for: "future-group") == "gearshape")
    }

    @Test("占位：密钥提示粘贴，带候选项的字段提示选或写，其余没有")
    func placeholder() {
        #expect(apiKey.placeholder == "粘贴 API Key")
        #expect(choice.placeholder == "选择或直接输入")
        #expect(model.placeholder.isEmpty)
    }

    @Test("是不是有候选项来源，看 options_from 是否为空")
    func listed() {
        #expect(choice.isListed)
        #expect(!model.isListed)
    }

    @Test("凭据是所有密钥当前值拼在一起")
    func credential() {
        #expect(group("deepseek", [model, apiKeySet, choice]).credential == secretValue)
    }

    @Test("余额条主副文案")
    func balanceBarText() {
        let items = deepseekBalance.items
        #expect(BalancePresentation.primaryValue(in: items) == "¥12.34")
        #expect(BalancePresentation.secondaryText(groupID: "deepseek", items: items) == "充值 ¥10.00\u{3000}赠送 ¥2.34")
        #expect(BalancePresentation.secondarySegments(groupID: "deepseek", items: items) == ["充值 ¥10.00", "赠送 ¥2.34"])
        #expect(BalancePresentation.secondarySegments(groupID: "deepseek", items: []).isEmpty)
    }

    @Test("菜单：第一项永远是「（未设置）」")
    func menuStartsWithUnset() {
        let foo = OptionChoice(value: "acme/foo:free", label: "Acme: Foo (free)")
        let list = ChoiceList.menu(choices: [foo], draft: "", state: .ok)
        #expect(list.map(\.label) == ["（未设置）", "Acme: Foo (free)"])
    }
}
