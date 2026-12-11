import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolFund

struct FundAPITests {
    @Test("读持仓走 GET /api/fund/funds，不带请求体")
    func readsTheFunds() async throws {
        let h = APIHarness()
        let body = String(decoding: try Fixture.data("fund/funds.json"), as: UTF8.self)
        h.transport.stub("GET", "/api/fund/funds", .json(body))
        let payload = try await LiveFundAPI(client: h.api).funds()
        #expect(payload.funds.count == 4)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/fund/funds")
        #expect(sent.body == nil)
    }

    @Test("服务器报错时抛它的原话，由页面写在失败提示里")
    func failureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/fund/funds", .apiFailure(status: 500, message: "基金服务暂时读不出持仓"))
        do {
            _ = try await LiveFundAPI(client: h.api).funds()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 500)
            #expect(error.message == "基金服务暂时读不出持仓")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
