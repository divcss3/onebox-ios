import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolFund

struct FundEtfAPITests {
    @Test("读纳指 ETF 走 GET /api/fund/etf，不带请求体")
    func readsTheComparison() async throws {
        let h = APIHarness()
        let body = String(decoding: try Fixture.data("fund/etf.json"), as: UTF8.self)
        h.transport.stub("GET", "/api/fund/etf", .json(body))
        let snapshot = try await LiveFundAPI(client: h.api).etf()
        #expect(snapshot.items.count == 12)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/fund/etf")
        #expect(sent.body == nil)
    }

    @Test("整块读不到时服务器回 502 与它的原话，由卡片写在失败提示里")
    func failureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/fund/etf", .apiFailure(status: 502, message: "取不到纳指 ETF 数据，请稍后再试"))
        do {
            _ = try await LiveFundAPI(client: h.api).etf()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 502)
            #expect(error.message == "取不到纳指 ETF 数据，请稍后再试")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("失败的夹具是 502 加那句原话：夹具与后端的 `etf_http.go` 说的一样")
    func theFailureFixtureMatchesTheBackend() throws {
        struct Envelope: Decodable {
            let code: Int
            let message: String
        }
        let envelope = try Fixture.decode(Envelope.self, from: "fund/etf-error.json")
        #expect(envelope.code == 502)
        #expect(envelope.message == "取不到纳指 ETF 数据，请稍后再试")
    }
}
