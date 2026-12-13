import Foundation
import Testing

@testable import ToolBinance

/// 五个下单类请求（开仓、加仓、撤单、改止盈价、一键平仓）的请求体：字段、键名与数字写法是 Web、OneBox 的后端与云服务共同的约定。
struct BinanceRequestsTests {
    private func text(_ request: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(request), as: UTF8.self)
    }

    @Test("开仓：side、qty（数字）、tp_usd（文本）")
    func open() throws {
        #expect(
            try text(BinanceOpenRequest(side: .long, qty: 3, tpUSD: "12.4"))
                == #"{"qty":3,"side":"long","tp_usd":"12.4"}"#)
        #expect(
            try text(BinanceOpenRequest(side: .short, qty: 0.5, tpUSD: "0.5"))
                == #"{"qty":0.5,"side":"short","tp_usd":"0.5"}"#)
        #expect(
            try text(BinanceOpenRequest(side: .long, qty: 1, tpUSD: "5.0", price: "612.35"))
                == #"{"price":"612.35","qty":1,"side":"long","tp_usd":"5.0"}"#)
    }

    @Test("加仓没给 tp_usd 时，请求体里没有这个键，而不是 null")
    func addWithoutATarget() throws {
        #expect(try text(BinanceAddRequest(side: .long, qty: 2)) == #"{"qty":2,"side":"long"}"#)
        #expect(
            try text(BinanceAddRequest(side: .long, qty: 1, price: "640.10"))
                == #"{"price":"640.10","qty":1,"side":"long"}"#)
        #expect(
            try text(BinanceAddRequest(side: .long, qty: 2, tpUSD: "20.0"))
                == #"{"qty":2,"side":"long","tp_usd":"20.0"}"#)
    }

    @Test("撤单只带方向，改止盈价带方向与价格（tp_price，文本）")
    func cancelAndTp() throws {
        #expect(try text(BinanceCancelRequest(side: .short)) == #"{"side":"short"}"#)
        #expect(
            try text(BinanceTpRequest(side: .long, tpPrice: "618.80")) == #"{"side":"long","tp_price":"618.80"}"#)
    }

    @Test("一键平仓只带方向：价格由云服务按它读到的盘口定，请求里没有这个键")
    func close() throws {
        #expect(try text(BinanceCloseRequest(side: .long)) == #"{"side":"long"}"#)
        #expect(try text(BinanceCloseRequest(side: .short)) == #"{"side":"short"}"#)
    }

    @Test("云服务认 0.1 张的整数倍，编成最短的十进制，不带浮点噪声：它不接受 0.30000000000000004")
    func tenthsEncodeExactly() throws {
        for tenths in 1...20000 {
            let quantity = Double(tenths) / 10
            let encoded = try text(QuantityOnly(qty: quantity))
            let expected = tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10).\(tenths % 10)"
            #expect(encoded == #"{"qty":\#(expected)}"#, "\(tenths) 个十分之一张")
        }
    }

    @Test("滑块给的数先收到 0.5 的网格再发：浮点噪声在这里就被收掉")
    func noiseNeverReachesTheWire() throws {
        let noisy = 1.4999999999999998
        #expect(noisy != 1.5)
        let snapped = BinanceQuantity.snap(noisy, lower: BinanceQuantity.minimum, upper: 8)
        #expect(try text(BinanceAddRequest(side: .long, qty: snapped)) == #"{"qty":1.5,"side":"long"}"#)
    }
}

/// 只带 `qty` 的请求：单独验证数字的写法。
private struct QuantityOnly: Encodable {
    let qty: Double
}
