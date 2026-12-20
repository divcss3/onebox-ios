import Foundation
import Testing

@testable import ToolSystem

struct SystemPresentationTests {
    @Test("设置组的图标")
    func groupSymbols() {
        #expect(GroupSymbol.name(for: "agent") == "terminal")
        #expect(GroupSymbol.name(for: "future-group") == "gearshape")
    }

    @Test("占位：密钥提示粘贴，文本没有占位")
    func placeholder() {
        #expect(apiKey.placeholder == "粘贴 DeepSeek API Key")
        #expect(model.placeholder.isEmpty)
    }

    @Test("凭据是所有密钥当前值拼在一起")
    func credential() {
        #expect(group("agent", [model, apiKeySet]).credential == secretValue)
    }

    @Test("余额条主副文案")
    func balanceBarText() {
        let items = deepseekBalance.items
        #expect(BalancePresentation.primaryValue(in: items) == "¥12.34")
        #expect(BalancePresentation.secondaryText(groupID: "agent", items: items) == "充值 ¥10.00\u{3000}赠送 ¥2.34")
        #expect(BalancePresentation.secondarySegments(groupID: "agent", items: items) == ["充值 ¥10.00", "赠送 ¥2.34"])
        #expect(BalancePresentation.secondarySegments(groupID: "agent", items: []).isEmpty)
    }
}
