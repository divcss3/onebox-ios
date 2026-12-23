import Foundation
import Testing

@testable import ToolBinance

@Suite struct BinanceStopLossTests {
    @Test func turnsPositiveMagnitudeIntoNegativeLossAndAcceptsEmptyClearing() {
        #expect(BinanceStopLoss.validate("100") == .init(amount: -100, error: ""))
        #expect(BinanceStopLoss.validate("100.5") == .init(amount: -100.5, error: ""))
        #expect(BinanceStopLoss.validate("  20  ") == .init(amount: -20, error: ""))
        #expect(BinanceStopLoss.validate("") == .init(amount: 0, error: ""))
    }

    @Test func rejectsNegativeZeroMalformedAndTooPreciseAmounts() {
        #expect(
            BinanceStopLoss.validate("-100")
                == .init(amount: nil, error: BinanceMessages.stopLossInvalid))
        #expect(
            BinanceStopLoss.validate("0")
                == .init(amount: nil, error: BinanceMessages.stopLossMustBePositive))
        #expect(
            BinanceStopLoss.validate("1.234")
                == .init(amount: nil, error: BinanceMessages.stopLossTooPrecise))
        #expect(
            BinanceStopLoss.validate("abc")
                == .init(amount: nil, error: BinanceMessages.stopLossInvalid))
    }

    @Test func computesStopPriceForLongAndShort() {
        #expect(
            BinanceStopLoss.price(side: .long, qty: 10, entry: 500, decimals: 2, lossAmount: -100) == 490)
        #expect(
            BinanceStopLoss.price(side: .short, qty: 10, entry: 500, decimals: 2, lossAmount: -100) == 510)
        #expect(
            BinanceStopLoss.price(side: .long, qty: 10, entry: 500, decimals: 2, lossAmount: -6000) == nil)
        #expect(
            BinanceStopLoss.price(side: .long, qty: 10, entry: 500, decimals: 2, lossAmount: 100) == nil)
    }

    @Test func formatsSavedLossAmountForTheInput() {
        #expect(BinanceStopLoss.inputText(-100) == "100")
        #expect(BinanceStopLoss.inputText(-100.5) == "100.5")
        #expect(BinanceStopLoss.inputText(0) == "")
    }

    @Test @MainActor func draftFollowsLiveEntryAndQuantityWithoutOverwritingAmount() throws {
        let reply = try decodeReply("state.json")
        let position = try #require(reply.state?.positions.first)
        let draft = StopLossDraft(position: position)
        draft.amountText = "100"
        #expect(draft.previewText == "490.00")
        #expect(draft.body()?.lossAmount == -100)
        draft.update(entry: 510, qty: 10)
        #expect(draft.amountText == "100")
        #expect(draft.previewText == "500.00")
    }
}
