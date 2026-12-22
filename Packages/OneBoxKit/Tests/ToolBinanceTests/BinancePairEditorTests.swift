import Foundation
import Testing

@testable import ToolBinance

@Suite @MainActor struct BinancePairEditorTests {
    @Test func editingShowsBaseSymbolWithoutUSDT() throws {
        let pair = try #require(decodeReply("state.json").pairs.first)
        let draft = PairEditorDraft(pair: pair)
        #expect(draft.editing)
        #expect(draft.symbol == "QQQ")
        #expect(draft.fullSymbol == "QQQUSDT")
    }

    @Test func addingAppendsUSDTToTheTypedBaseName() throws {
        let draft = PairEditorDraft(pair: nil)
        draft.symbol = " eth "
        let body = try #require(draft.writeBody())
        #expect(body == BinancePairWrite(symbol: "ETHUSDT", qty: 10, offset: 1, spread: 1))
        draft.symbol = "ethusdt"
        #expect(draft.writeBody()?.symbol == "ETHUSDT")
    }

    @Test func addingRejectsAMissingBaseName() {
        let draft = PairEditorDraft(pair: nil)
        draft.symbol = " usdt "
        #expect(draft.writeBody() == nil)
        #expect(draft.failure == "请填写交易对名称")
    }
}
