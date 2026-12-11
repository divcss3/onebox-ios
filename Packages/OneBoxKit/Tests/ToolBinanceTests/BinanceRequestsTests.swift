import Foundation
import Testing

@testable import ToolBinance

/// 四个下单类请求的请求体：字段、键名与数字写法是 Web、OneBox 的后端与云服务共同的约定。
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
            try text(BinanceOpenRequest(side: .short, qty: 0.1, tpUSD: "0.2"))
                == #"{"qty":0.1,"side":"short","tp_usd":"0.2"}"#)
    }

    @Test("加仓没给 tp_usd 时，请求体里没有这个键，而不是 null")
    func addWithoutATarget() throws {
        #expect(try text(BinanceAddRequest(side: .long, qty: 2)) == #"{"qty":2,"side":"long"}"#)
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

    @Test("0.1 张的整数倍编成最短的十进制，不带浮点噪声：云服务不接受 0.30000000000000004")
    func tenthsEncodeExactly() throws {
        for tenths in 1...20000 {
            let quantity = Double(tenths) / 10
            let encoded = try text(QuantityOnly(qty: quantity))
            let expected = tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10).\(tenths % 10)"
            #expect(encoded == #"{"qty":\#(expected)}"#, "\(tenths) 个十分之一张")
        }
    }

    @Test("滑块给的数先收到网格再发：浮点噪声在这里就被收掉")
    func noiseNeverReachesTheWire() throws {
        let noisy = 0.1 + 0.2
        #expect(noisy != 0.3)
        let snapped = BinanceQuantity.snap(noisy, lower: 0.1, upper: 8)
        #expect(try text(BinanceAddRequest(side: .long, qty: snapped)) == #"{"qty":0.3,"side":"long"}"#)
    }
}

/// 只带 `qty` 的请求：单独验证数字的写法。
private struct QuantityOnly: Encodable {
    let qty: Double
}
