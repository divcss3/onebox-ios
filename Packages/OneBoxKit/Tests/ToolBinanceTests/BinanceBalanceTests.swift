import Foundation
import Testing

@testable import ToolBinance

@Suite @MainActor struct BinanceBalanceTests {
    @Test func formatsDecimalStringsWithoutFloat() {
        #expect(BinanceBalanceFormat.usdt("125.5") == "125.50")
        #expect(BinanceBalanceFormat.usdt("1000000.12345678") == "1,000,000.12")
        #expect(BinanceBalanceFormat.usdt("1201.31566697") == "1,201.32")
        #expect(BinanceBalanceFormat.usdt("999.995") == "1,000.00")
        #expect(BinanceBalanceFormat.usdt("1.005") == "1.01")
        #expect(BinanceBalanceFormat.usdt("-0.004") == "0.00")
        #expect(BinanceBalanceFormat.usdt("-1.235") == "-1.24")
        #expect(BinanceBalanceFormat.usdt("0") == "0.00")
        #expect(BinanceBalanceFormat.usdt("") == "—")
    }

    @Test func showsBalanceWithDollarSign() {
        #expect(BinanceBalanceFormat.dollar("125.5") == "$125.50")
        #expect(BinanceBalanceFormat.dollar("1000000.12345678") == "$1,000,000.12")
        #expect(BinanceBalanceFormat.dollar("-1.235") == "-$1.24")
        #expect(BinanceBalanceFormat.dollar("-0.004") == "$0.00")
        #expect(BinanceBalanceFormat.dollar("") == "—")
    }

    @Test func decodesBalanceFixture() throws {
        let envelope = try JSONDecoder().decode(
            FixtureEnvelope<BinanceBalanceReply>.self, from: fixtureJSON("balance.json"))
        let reply = envelope.data
        #expect(reply.error == "")
        let balance = try #require(reply.balance)
        #expect(balance.quoteAsset == "USDT")
        #expect(balance.total == "125.5")
        #expect(balance.wallets.count == 3)
        #expect(balance.wallets[0].walletName == "Spot")
        #expect(balance.wallets[2].activate == false)
    }

    @Test func modelStoresBalanceAndError() async throws {
        let api = ScriptedBinanceAPI()
        api.balanceReply = .success(
            BinanceBalanceReply(
                balance: BinanceAccountBalance(
                    quoteAsset: "USDT", total: "125.5", observedAt: 1,
                    wallets: [BinanceWalletBalance(walletName: "Spot", activate: true, balance: "100")]),
                error: ""))
        let model = BinanceBalanceModel(api: api)
        await model.load()
        #expect(model.balance?.total == "125.5")
        #expect(model.error == "")

        api.balanceReply = .success(BinanceBalanceReply(balance: nil, error: "钱包余额暂时读不到"))
        await model.load()
        #expect(model.balance?.total == "125.5")
        #expect(model.error == "钱包余额暂时读不到")
    }
}
