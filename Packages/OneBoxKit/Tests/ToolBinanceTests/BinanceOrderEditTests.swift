import Testing

@testable import ToolBinance

@Suite @MainActor struct BinanceOrderEditTests {
    @Test func validation() {
        #expect(BinanceOrderEdit.validatePrice("506.51", decimals: 2) == "")
        #expect(BinanceOrderEdit.validatePrice("abc", decimals: 2) == "请输入有效的数字")
        #expect(BinanceOrderEdit.validatePrice("0", decimals: 2) == "价格要大于 0")
        #expect(BinanceOrderEdit.validatePrice("506.515", decimals: 2) == "价格最多 2 位小数")
        #expect(BinanceOrderEdit.validateQty("10", decimals: 2, maxQty: 10) == "")
        #expect(BinanceOrderEdit.validateQty("0", decimals: 2, maxQty: 10) == "数量要大于 0")
        #expect(BinanceOrderEdit.validateQty("10.001", decimals: 2, maxQty: 10) == "数量最多 2 位小数")
        #expect(BinanceOrderEdit.validateQty("10.5", decimals: 2, maxQty: 10) == "委托数量不能超过当前持仓数量")
        #expect(BinanceOrderEdit.validateQty("100", decimals: 2, maxQty: nil) == "")
    }

    @Test func draftsBuildRequestsAndRejectBadInput() throws {
        let reply = try decodeReply("state.json")
        let position = try #require(reply.state?.positions.first)
        let close = ManualCloseDraft(position: position)
        #expect(close.mark == 505)
        let closeBody = try #require(close.body())
        #expect(closeBody.price == "506.51")
        #expect(closeBody.qty == "10")
        close.qtyText = "11"
        #expect(close.body() == nil)
        #expect(close.failure == "委托数量不能超过当前持仓数量")

        let order = try #require(reply.state?.orders.first)
        #expect(BinanceOrderEdit.isEditable(order))
        #expect(BinanceOrderEdit.closes(order))
        let draft = ModifyOrderDraft(order: order, field: .qty, maxQty: 10)
        #expect(draft.title == "修改委托数量")
        let unchanged = try #require(draft.body())
        #expect(unchanged.price == "506.51")
        #expect(unchanged.qty == "10")
        draft.value = "11"
        #expect(draft.body() == nil)
        #expect(draft.failure == "委托数量不能超过当前持仓数量")
        draft.value = "8"
        let modifyBody = try #require(draft.body())
        #expect(modifyBody.id == "o123456")
        #expect(modifyBody.price == "506.51")
        #expect(modifyBody.qty == "8")
    }
}
