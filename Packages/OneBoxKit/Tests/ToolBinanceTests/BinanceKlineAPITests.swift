import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

struct BinanceKlineAPITests {
    private func body(_ file: String) throws -> String {
        String(decoding: try Fixture.data("binance/\(file)"), as: UTF8.self)
    }

    @Test("读 K 线走 GET /api/binance/klines?interval=…，第一次不带 from，也不带请求体")
    func readsTheWholeSeries() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/binance/klines", .json(try body("klines-15m.json")))

        let reply = try await LiveBinanceAPI(client: h.api).klines(interval: .minutes15, from: nil)

        #expect(reply.candles.count == 140)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/binance/klines")
        #expect(sent.query == "interval=15m")
        #expect(sent.body == nil)
    }

    @Test("补最新的几根带 from（毫秒）：参数的先后固定是 interval、from，夹具的路由表按这串文字匹配")
    func readsOnlyTheTail() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/binance/klines", .json(try body("klines-tail-3m.json")))

        _ = try await LiveBinanceAPI(client: h.api).klines(interval: .minutes3, from: 1_796_726_340_000)

        let sent = try #require(h.transport.lastRequest)
        #expect(sent.query == "interval=3m&from=1796726340000")
    }

    @Test("四个周期的写法都是币安的")
    func everyIntervalIsSpelledTheBinanceWay() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/binance/klines", .json(try body("klines-empty.json")))
        let api = LiveBinanceAPI(client: h.api)

        var queries: [String?] = []
        for interval in BinanceKlineInterval.allCases {
            _ = try await api.klines(interval: interval, from: nil)
            queries.append(h.transport.lastRequest?.query)
        }

        #expect(queries == ["interval=3m", "interval=15m", "interval=4h", "interval=1d"])
    }

    @Test("读失败时服务器的原话与信封里的代号原样交回，由图自己说明")
    func failureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/binance/klines",
            .apiFailure(status: 502, message: "连不上云服务", data: ["code": "cloud_unreachable"]))
        do {
            _ = try await LiveBinanceAPI(client: h.api).klines(interval: .hours4, from: nil)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 502)
            #expect(error.message == "连不上云服务")
            #expect(error.data?["code"]?.stringValue == "cloud_unreachable")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("回应的形状不对时是「无法识别的响应」，不是崩溃")
    func malformedReplyIsUnrecognised() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/binance/klines", .json(#"{"code":0,"message":"ok","data":{"interval":"3m"}}"#))
        do {
            _ = try await LiveBinanceAPI(client: h.api).klines(interval: .minutes3, from: nil)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.message == Messages.unrecognisedResponse)
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    // MARK: 订阅

    @Test("读订阅走 GET /api/binance/cross")
    func readsTheSubscription() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/binance/cross", .json(try body("cross-3m.json")))

        let reply = try await LiveBinanceAPI(client: h.api).cross()

        #expect(reply == BinanceCrossSubscription(interval: "3m"))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/binance/cross")
        #expect(sent.query == nil)
        #expect(sent.body == nil)
    }

    @Test("改订阅走 PUT /api/binance/cross，请求体只有 interval；回的是保存后的订阅")
    func savesTheSubscription() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/binance/cross", .json(try body("cross-15m.json")))

        let reply = try await LiveBinanceAPI(client: h.api).setCross("15m")

        #expect(reply == BinanceCrossSubscription(interval: "15m"))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.path == "/api/binance/cross")
        #expect(sent.bodyText == #"{"interval":"15m"}"#)
    }

    @Test("取消订阅发的是空串，字段一定在")
    func cancelsWithAnEmptyString() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/binance/cross", .json(try body("cross-none.json")))

        let reply = try await LiveBinanceAPI(client: h.api).setCross("")

        #expect(reply == BinanceCrossSubscription(interval: ""))
        #expect(h.transport.lastRequest?.bodyText == #"{"interval":""}"#)
    }

    @Test("改订阅失败时服务器的原话原样交回")
    func savingFailureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/binance/cross", .apiFailure(status: 500, message: "服务器出错了"))
        do {
            _ = try await LiveBinanceAPI(client: h.api).setCross("3m")
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 500)
            #expect(error.message == "服务器出错了")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
