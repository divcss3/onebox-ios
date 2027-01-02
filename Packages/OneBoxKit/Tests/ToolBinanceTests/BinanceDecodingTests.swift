import Foundation
import Testing

@testable import ToolBinance

@Suite struct BinanceDecodingTests {
    @Test func decodesDefaultState() throws {
        let reply = try decodeReply("state.json")
        #expect(reply.link.status == BinanceLink.ok)
        #expect(reply.pairs.count == 4)
        #expect(reply.pairs[0].symbol == "QQQUSDT")
        #expect(reply.pairs[0].session?.type == "REGULAR")
        #expect(reply.pairs[0].session?.startTime == 1_796_635_800_000)
        #expect(reply.pairs[0].session?.endTime == 1_796_659_200_000)
        #expect(reply.pairs[1].session == nil)
        let account = try #require(reply.state)
        #expect(account.positions.count == 2)
        #expect(account.orders.count == 2)
        #expect(account.positions[0].target == 510)
        #expect(account.positions[0].stopLoss == 0)
        #expect(account.positions[0].stopLossAmount == 0)
        #expect(account.positions[0].progress == 0.5)
        #expect(account.positions[0].liquidation == 495.2)
        #expect(account.positions[0].last == 505)
        #expect(account.positions[0].fundingRate == 0.0001)
        #expect(account.positions[0].nextFundingTime == 1_796_660_130_000)
        #expect(account.positions[0].fundingFee == -0.505)
        #expect(account.positions[1].liquidation == 9.1)
        #expect(account.positions[1].fundingFee == 0)
        #expect(account.orders[0].positionSide == .long)
        #expect(account.orders[0].last == 505)
        #expect(account.orders[0].progress == 0.77)
        #expect(account.orders[0].progressTone == .rise)
        #expect(account.orders[1].progress == 0)
        #expect(account.orders[1].progressTone == .neutral)
    }

    @Test func decodesStopLossWithPosition() throws {
        let reply = try decodeReply("reply-stop-loss.json")
        let position = try #require(reply.state?.positions.first)
        #expect(position.stopLoss == 490)
        #expect(position.stopLossAmount == -100)
    }

    @Test func decodesFlatState() throws {
        let reply = try decodeReply("state-flat.json")
        #expect(reply.state?.positions.isEmpty == true)
        #expect(reply.state?.orders.isEmpty == true)
        #expect(reply.stats == nil)
    }

    @Test func missingFundingFieldsDefaultToZero() throws {
        let json = """
            {"link":{"status":"ok","message":""},"pairs":[],"state":{"server_time":1,"observed_at":1,"stale":false,"problem":null,"positions":[{"symbol":"QQQUSDT","side":"long","qty":1,"entry":500,"mark":505,"last":505,"unrealized":5,"close_price":506,"liquidation":495,"target":510,"progress":0.5,"configured":true,"price_decimals":2,"qty_decimals":2,"stop_loss":0,"stop_loss_amount":0}],"orders":[]},"stats":null}
            """
        let reply = try JSONDecoder().decode(BinanceReply.self, from: Data(json.utf8))
        let position = try #require(reply.state?.positions.first)
        #expect(position.fundingRate == 0)
        #expect(position.nextFundingTime == 0)
        #expect(position.fundingFee == 0)
    }

    @Test func decodesUnreachable() throws {
        let reply = try decodeReply("state-unreachable.json")
        #expect(reply.link.status == "unreachable")
        #expect(reply.state == nil)
        #expect(reply.pairs.count == 1)
    }

    @Test func decodesPairsWithoutSessionFromOldCloud() throws {
        let json = """
            {"link":{"status":"ok","message":""},"pairs":[{"symbol":"QQQUSDT","qty":1,"offset":1,"spread":10,"last":505,"change_pct":1.2,"price_decimals":2,"qty_decimals":2}],"state":null,"stats":null}
            """
        let reply = try JSONDecoder().decode(BinanceReply.self, from: Data(json.utf8))
        #expect(reply.pairs.count == 1)
        #expect(reply.pairs[0].session == nil)
    }

    @Test func nullArraysBecomeEmpty() throws {
        let json = """
            {"link":{"status":"ok","message":""},"pairs":[],"state":{"server_time":1,"observed_at":1,"stale":false,"problem":null,"positions":null,"orders":null},"stats":null}
            """
        let reply = try JSONDecoder().decode(BinanceReply.self, from: Data(json.utf8))
        #expect(reply.state?.positions.isEmpty == true)
        #expect(reply.state?.orders.isEmpty == true)
    }
}
