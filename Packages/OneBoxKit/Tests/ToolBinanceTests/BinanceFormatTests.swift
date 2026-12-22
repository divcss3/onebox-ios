import Foundation
import Testing

@testable import ToolBinance

struct BinanceFormatTests {
    @Test func priceWithoutGrouping() {
        #expect(BinanceFormat.price(96500.0, decimals: 1) == "96500.0")
        #expect(BinanceFormat.price(505.0, decimals: 2) == "505.00")
    }

    @Test func qtyTrimsZeros() {
        #expect(BinanceFormat.qty(10, decimals: 2) == "10")
        #expect(BinanceFormat.qty(0.1, decimals: 3) == "0.1")
    }

    @Test func dollarSign() {
        #expect(BinanceFormat.dollar(50) == "+$50.00")
        #expect(BinanceFormat.dollar(-12.65) == "-$12.65")
    }

    @Test func pairNameDropsUsdtFromDisplayedSymbol() {
        #expect(BinanceFormat.pairName("QQQUSDT") == "QQQ")
        #expect(BinanceFormat.pairName("BTCUSDT") == "BTC")
        #expect(BinanceFormat.pairName("ETHBTC") == "ETHBTC")
    }

    @Test func liquidationPrice() {
        #expect(BinanceFormat.liquidationPrice(495.2, decimals: 2) == "495.20")
        #expect(BinanceFormat.liquidationPrice(100_000, decimals: 2) == "100000.00")
        #expect(BinanceFormat.liquidationPrice(100_000.01, decimals: 2) == "--")
        #expect(BinanceFormat.liquidationPrice(0, decimals: 2) == "—")
    }
}
