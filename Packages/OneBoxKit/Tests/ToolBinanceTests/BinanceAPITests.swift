import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

struct BinanceAPITests {
    @Test("读状态走 GET /api/binance/state，不带请求体")
    func readsTheState() async throws {
        let h = APIHarness()
        let body = String(decoding: try Fixture.data("binance/state.json"), as: UTF8.self)
        h.transport.stub("GET", "/api/binance/state", .json(body))
        let reply = try await LiveBinanceAPI(client: h.api).state()
        guard case .current(let state) = reply.state else {
            Issue.record("应该认得")
            return
        }
        #expect(state.symbol == "QQQUSDT")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/binance/state")
        #expect(sent.body == nil)
    }

    @Test("读失败时服务器的原话原样交回，由页面写在横幅里")
    func failureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/binance/state", .apiFailure(status: 500, message: "币安服务暂时读不出状态"))
        do {
            _ = try await LiveBinanceAPI(client: h.api).state()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 500)
            #expect(error.message == "币安服务暂时读不出状态")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("回应的形状不对时是「无法识别的响应」，不是崩溃")
    func malformedReplyIsUnrecognised() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/binance/state", .json(#"{"code":0,"message":"ok","data":{"state":{}}}"#))
        do {
            _ = try await LiveBinanceAPI(client: h.api).state()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.message == Messages.unrecognisedResponse)
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    // MARK: 下单类（会动真钱：只用假传输层，不连任何真实服务器）

    private func stateBody() throws -> String {
        String(decoding: try Fixture.data("binance/state.json"), as: UTF8.self)
    }

    /// bodyText 是请求体原文：键按字母排序，数字怎么写就是怎么发给云服务的。
    private func bodyText(_ sent: StubTransport.SentRequest) throws -> String {
        String(decoding: try #require(sent.body), as: UTF8.self)
    }

    @Test("开仓走 POST /api/binance/open：数量是 JSON 数字、止盈金额是文本，时限 45 秒，回的是新的状态")
    func opens() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/binance/open", .json(try stateBody()))
        let reply = try await LiveBinanceAPI(client: h.api).open(
            BinanceOpenRequest(side: .long, qty: 0.5, tpUSD: "5.0"))
        guard case .current = reply.state else {
            Issue.record("应该认得回来的状态")
            return
        }
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/binance/open")
        #expect(try bodyText(sent) == #"{"qty":0.5,"side":"long","tp_usd":"5.0"}"#)
        #expect(sent.urlRequest.timeoutInterval == 45)
    }

    @Test("加仓走 POST /api/binance/add：没动过止盈金额就不带 tp_usd；带了就是文本")
    func adds() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/binance/add", .json(try stateBody()))
        let api = LiveBinanceAPI(client: h.api)

        _ = try await api.add(BinanceAddRequest(side: .short, qty: 2))
        var sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/binance/add")
        #expect(try bodyText(sent) == #"{"qty":2,"side":"short"}"#)
        #expect(sent.urlRequest.timeoutInterval == 45)

        _ = try await api.add(BinanceAddRequest(side: .long, qty: 1.5, tpUSD: "20.0"))
        sent = try #require(h.transport.lastRequest)
        #expect(try bodyText(sent) == #"{"qty":1.5,"side":"long","tp_usd":"20.0"}"#)
    }

    @Test("撤单走 POST /api/binance/cancel，只带方向")
    func cancels() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/binance/cancel", .json(try stateBody()))
        _ = try await LiveBinanceAPI(client: h.api).cancel(BinanceCancelRequest(side: .short))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/binance/cancel")
        #expect(try bodyText(sent) == #"{"side":"short"}"#)
        #expect(sent.urlRequest.timeoutInterval == 45)
    }

    @Test("改止盈价走 POST /api/binance/tp：价格是十进制文本，键是 tp_price")
    func setsTheTakeProfit() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/binance/tp", .json(try stateBody()))
        _ = try await LiveBinanceAPI(client: h.api).setTp(BinanceTpRequest(side: .long, tpPrice: "618.80"))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/binance/tp")
        #expect(try bodyText(sent) == #"{"side":"long","tp_price":"618.80"}"#)
        #expect(sent.urlRequest.timeoutInterval == 45)
    }

    @Test("一键平仓走 POST /api/binance/close：只带方向，不带价格（价格由云服务按盘口定），时限 45 秒")
    func closes() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/binance/close", .json(try stateBody()))
        let api = LiveBinanceAPI(client: h.api)

        let reply = try await api.close(BinanceCloseRequest(side: .short))
        guard case .current = reply.state else {
            Issue.record("应该认得回来的状态")
            return
        }
        var sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/binance/close")
        #expect(try bodyText(sent) == #"{"side":"short"}"#)
        #expect(sent.urlRequest.timeoutInterval == 45)

        _ = try await api.close(BinanceCloseRequest(side: .long))
        sent = try #require(h.transport.lastRequest)
        #expect(try bodyText(sent) == #"{"side":"long"}"#)
    }

    @Test("下单类请求的时限是 45 秒：比 OneBox 等云服务的 35 秒还长，页面不能先放弃")
    func theActionTimeout() {
        #expect(LiveBinanceAPI.actionTimeout == .seconds(45))
    }

    @Test("下单类失败时，服务器的原话与信封里的代号原样交回：页面靠代号分清「没执行」与「不知道」")
    func failureKeepsTheCode() async {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/binance/open",
            .apiFailure(status: 409, message: "有一张开仓单还没成交", data: ["code": "entry_pending"]))
        do {
            _ = try await LiveBinanceAPI(client: h.api).open(BinanceOpenRequest(side: .long, qty: 1, tpUSD: "5.0"))
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 409)
            #expect(error.message == "有一张开仓单还没成交")
            #expect(error.data?["code"]?.stringValue == "entry_pending")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
