import Foundation
import Testing

@testable import ToolBinance

@Suite @MainActor struct BinanceOrderEditTests {
    @Test func validation() {
        #expect(BinanceOrderEdit.validatePrice("506.51", decimals: 2) == "")
        #expect(BinanceOrderEdit.validatePrice("abc", decimals: 2) == "请输入有效的数字")
        #expect(BinanceOrderEdit.validatePrice("0", decimals: 2) == "价格要大于 0")
        #expect(BinanceOrderEdit.validatePrice("506.515", decimals: 2) == "价格最多 2 位小数")
        #expect(BinanceOrderEdit.validateQty("", decimals: 2, maxQty: nil) == "请输入有效的数字")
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
        #expect(close.last == 505)
        let closeBody = try #require(close.body())
        #expect(closeBody.price == "506.51")
        #expect(closeBody.qty == "10")
        close.priceText = "507.00"
        close.qtyText = "5"
        close.update(last: 506.25, maxQty: 8)
        #expect(close.last == 506.25)
        #expect(close.maxQty == 8)
        #expect(close.priceText == "507.00")
        #expect(close.qtyText == "5")
        let updatedBody = try #require(close.body())
        #expect(updatedBody.price == "507.00")
        #expect(updatedBody.qty == "5")
        close.qtyText = "11"
        #expect(close.body() == nil)
        #expect(close.failure == "委托数量不能超过当前持仓数量")

        let order = try #require(reply.state?.orders.first)
        #expect(BinanceOrderEdit.isEditable(order))
        #expect(BinanceOrderEdit.closes(order))
        #expect(BinanceOrderEdit.closeOrder(for: position, orders: reply.state?.orders ?? [])?.id == "o123456")
        let draft = ModifyOrderDraft(order: order, field: .qty, maxQty: 10)
        #expect(draft.title == "修改委托数量")
        #expect(draft.last == 505)
        draft.update(last: 506.25)
        #expect(draft.last == 506.25)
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

    @Test func orderDraftDefaultsToPairQtyAndRejectsInvalidInput() throws {
        let reply = try decodeReply("state.json")
        let pair = try #require(reply.pairs.first)
        let draft = OrderDraft(pair: pair)
        #expect(draft.qtyText == "10")
        #expect(draft.qtyError == "")
        #expect(draft.priceText == "")
        #expect(draft.priceError == "")
        let request = try #require(draft.request(side: .long))
        #expect(request == BinanceOrderRequest(symbol: "QQQUSDT", side: .long, qty: "10"))
        let resetKey = draft.resetKey(writesBlocked: false)
        #expect(draft.resetKey(writesBlocked: false) == resetKey)
        #expect(draft.resetKey(writesBlocked: true) != resetKey)
        draft.priceText = "499.50"
        #expect(draft.resetKey(writesBlocked: false) != resetKey)
        draft.priceText = ""

        draft.qtyText = " "
        #expect(draft.qtyError == "请输入有效的数字")
        #expect(draft.request(side: .long) == nil)
        draft.qtyText = "0"
        #expect(draft.qtyError == "数量要大于 0")
        draft.qtyText = "1.234"
        #expect(draft.qtyError == "数量最多 2 位小数")
        draft.qtyText = "2.5"
        #expect(draft.request(side: .short)?.qty == "2.5")

        draft.priceText = "abc"
        #expect(draft.priceError == "请输入有效的数字")
        #expect(draft.request(side: .long) == nil)
        draft.priceText = "0"
        #expect(draft.priceError == "价格要大于 0")
        draft.priceText = "499.505"
        #expect(draft.priceError == "价格最多 2 位小数")
        draft.priceText = " "
        #expect(draft.priceError == "")
        #expect(draft.request(side: .long)?.price == nil)
        draft.priceText = " 499.50 "
        #expect(draft.priceError == "")
        let priced = try #require(draft.request(side: .short))
        #expect(priced.qty == "2.5")
        #expect(priced.price == "499.50")

        let btc = try #require(reply.pairs.first { $0.symbol == "BTCUSDT" })
        #expect(OrderDraft(pair: btc).qtyText == "0.1")
    }

    @Test func closeOrderMatchesPositionAndSkipsConditionalAndOpeningOrders() throws {
        let reply = try decodeReply("state.json")
        let position = try #require(reply.state?.positions.first { $0.side == .long })
        let orders = try #require(reply.state?.orders)
        #expect(BinanceOrderEdit.closeOrder(for: position, orders: orders)?.id == "o123456")
        #expect(BinanceOrderEdit.closeOrder(for: position, orders: orders.filter { $0.positionSide == .short }) == nil)

        let extraJSON = """
            [
              {
                "id": "a1", "symbol": "QQQUSDT", "side": "SELL", "position_side": "long", "tag": "止盈平多",
                "price": 510, "qty": 10, "filled": 0, "time": 1766077400000, "mark": 505,
                "price_decimals": 2, "qty_decimals": 2
              },
              {
                "id": "o1000", "symbol": "QQQUSDT", "side": "BUY", "position_side": "long", "tag": "买入做多",
                "price": 490, "qty": 10, "filled": 0, "time": 1766077500000, "mark": 505,
                "price_decimals": 2, "qty_decimals": 2
              },
              {
                "id": "o999", "symbol": "QQQUSDT", "side": "SELL", "position_side": "long", "tag": "平多",
                "price": 508, "qty": 10, "filled": 0, "time": 1766077300000, "mark": 505,
                "price_decimals": 2, "qty_decimals": 2
              }
            ]
            """
        let extra = try JSONDecoder().decode([BinanceOrder].self, from: Data(extraJSON.utf8))
        #expect(BinanceOrderEdit.closeOrder(for: position, orders: orders + extra)?.id == "o999")
    }
}
