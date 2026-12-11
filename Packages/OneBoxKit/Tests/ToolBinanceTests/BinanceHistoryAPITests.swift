import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

struct BinanceHistoryAPITests {
    private func body(_ file: String) throws -> String {
        String(decoding: try Fixture.data("binance/\(file)"), as: UTF8.self)
    }

    @Test("读历史走 GET /api/binance/history，不带查询串，也不带请求体")
    func readsTheHistory() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/binance/history", .json(try body("history.json")))

        let reply = try await LiveBinanceAPI(client: h.api).history()

        let history = try #require(reply.history)
        #expect(history.days.count == 21)
        #expect(history.today == "2026-12-08")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/binance/history")
        #expect(sent.query == nil)
        #expect(sent.body == nil)
    }

    @Test("账本还没开始记账：回应是 200，history 为 null，读成 nil")
    func aNullHistoryIsNotAnError() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/binance/history", .json(try body("history-empty.json")))

        let reply = try await LiveBinanceAPI(client: h.api).history()

        #expect(reply.history == nil)
    }

    @Test("读失败时服务器的原话原样交回，由页面决定说不说（它不说：日历留着上一份）")
    func failureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/binance/history", .apiFailure(status: 500, message: "读取账本失败"))
        do {
            _ = try await LiveBinanceAPI(client: h.api).history()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 500)
            #expect(error.message == "读取账本失败")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("回应的形状不对时是「无法识别的响应」，不是崩溃")
    func malformedReplyIsUnrecognised() async {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/binance/history",
            .json(#"{"code":0,"message":"ok","data":{"history":{"first":"2026-11-01"}}}"#))
        do {
            _ = try await LiveBinanceAPI(client: h.api).history()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.message == Messages.unrecognisedResponse)
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
