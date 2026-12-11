import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@Suite("APIClient：失败")
struct APIClientFailureTests {
    @Test("失败信封变成 ApiError：状态码、信封里的 code、服务器的原话")
    func anErrorEnvelopeBecomesAnApiError() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/items/9", .apiFailure(status: 404, message: "记录不存在"))

        let error = await failureOf { try await h.api.get("/items/9") as Empty }

        #expect(error.status == 404)
        #expect(error.code == 404)
        #expect(error.message == "记录不存在")
        #expect(h.unauthorized.count == 0)
    }

    @Test("失败信封里的 data 随错误一起交出来，比如指明哪个字段有问题")
    func anErrorEnvelopeCarriesItsData() async {
        let h = APIHarness()
        h.transport.stub("POST", "/api/things", .apiFailure(status: 409, message: "名称已被使用", data: ["field": "code"]))

        let error = await failureOf { try await h.api.post("/things", body: .json([String: String]())) as Empty }

        #expect(error.status == 409)
        #expect(error.data == ["field": "code"])
    }

    @Test("代理回的 HTML 错误页不是 JSON：给出带状态码的话，不崩")
    func survivesAProxyErrorPage() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/status", .text("<html>Bad Gateway</html>", status: 502, contentType: "text/html"))

        let error = await failureOf { try await h.api.get("/status") as Empty }

        #expect(error.status == 502)
        #expect(error.message == "服务暂时不可用（HTTP 502）")
    }

    @Test("成功状态但响应体不是信封：说无法识别")
    func rejectsASuccessStatusWhoseBodyIsNotAnEnvelope() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/status", .text("<html>hello</html>", status: 200, contentType: "text/html"))

        let error = await failureOf { try await h.api.get("/status") as Empty }

        #expect(error.status == 200)
        #expect(error.message == "服务器返回了无法识别的响应")
    }

    @Test(
        "这些 JSON 不是信封：数组、null、字符串、缺 code、缺 message、code 不是数字",
        arguments: [
            "[]", "null", "\"hello\"",
            #"{"message":"x","data":null}"#,
            #"{"code":0,"data":null}"#,
            #"{"code":"0","message":"ok","data":null}"#,
        ])
    func doesNotTakeThisForAnEnvelope(text: String) async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/status", .json(text))

        let error = await failureOf { try await h.api.get("/status") as Empty }

        #expect(error.message == "服务器返回了无法识别的响应")
    }

    @Test("错误响应是 JSON 但不是信封：带上状态码")
    func reportsTheStatusWhenAnErrorResponseIsJSONButNotAnEnvelope() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/status", .json(#"{"error":"upstream exploded"}"#, status: 500))

        let error = await failureOf { try await h.api.get("/status") as Empty }

        #expect(error.status == 500)
        #expect(error.message == "服务暂时不可用（HTTP 500）")
    }

    @Test("HTTP 200 下信封自己报错（code 不是 0），也是失败，code 与话照实交出")
    func anEnvelopeThatReportsAnErrorFailsEvenUnderHTTP200() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/status", .apiFailure(status: 200, message: "weird", code: 7))

        let error = await failureOf { try await h.api.get("/status") as Empty }

        #expect(error.status == 200)
        #expect(error.code == 7)
        #expect(error.message == "weird")
    }

    @Test("HTTP 状态是失败的，即使响应体声称成功，也是失败")
    func aFailingStatusFailsEvenWhenTheBodyClaimsSuccess() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/status", .json(#"{"code":0,"message":"ok","data":1}"#, status: 500))

        let error = await failureOf { try await h.api.get("/status") as Empty }

        #expect(error.status == 500)
    }

    @Test("失败信封没写原因时，话里写明状态码")
    func namesTheStatusWhenAnErrorEnvelopeHasNoMessage() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/status", .apiFailure(status: 500, message: ""))

        let error = await failureOf { try await h.api.get("/status") as Empty }

        #expect(error.message == "请求失败（HTTP 500）")
    }

    @Test("成功信封的 data 形状与要的模型对不上：说无法识别，而不是抛出解码细节")
    func aDataShapeMismatchIsUnrecognised() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/items", .ok(["id": "not a number"]))

        let error = await failureOf { try await h.api.get("/items") as Item }

        #expect(error.status == 200)
        #expect(error.message == "服务器返回了无法识别的响应")
    }

    @Test(
        "没连上服务器的各种情形都是 status 0 的网络失败",
        arguments: [
            URLError.Code.notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost,
            .dnsLookupFailed, .secureConnectionFailed, .badServerResponse,
        ])
    func reportsANetworkFailureAsStatusZero(code: URLError.Code) async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/status", .failure(URLError(code)))

        let error = await failureOf { try await h.api.get("/status") as Empty }

        #expect(error.status == 0)
        #expect(error.isNetwork)
        #expect(error.message == "网络连接失败，请检查网络后重试")
    }

    @Test("系统自己报的超时按「请求超时」说")
    func aSystemTimeoutIsATimeout() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/status", .failure(URLError(.timedOut)))

        let error = await failureOf { try await h.api.get("/status") as Empty }

        #expect(error.status == 0)
        #expect(error.message == "请求超时，请稍后重试")
    }

    @Test("系统拒绝明文 http（App Transport Security）：说清楚只有 https 域名或内网地址能连，而不是笼统的网络失败")
    func aBlockedPlainHTTPConnectionSaysWhatIsAllowed() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/status", .failure(URLError(.appTransportSecurityRequiresSecureConnection)))

        let error = await failureOf { try await h.api.get("/status") as Empty }

        #expect(error.status == 0)
        #expect(error.message == "连不上：只有 https 域名或内网地址可以连接")
    }

    @Test("传输层抛出任何别的错误，也只对用户说网络失败，不泄露内部细节")
    func unknownTransportErrorsDoNotLeakDetails() async {
        struct Internal: Error, CustomStringConvertible { let description = "secret internal detail" }
        let h = APIHarness()
        h.transport.stub("GET", "/api/status", .failure(Internal()))

        let error = await failureOf { try await h.api.get("/status") as Empty }

        #expect(error.status == 0)
        #expect(error.message == "网络连接失败，请检查网络后重试")
    }

    @Test("超过时限就放弃：差一点还在等，过了就报请求超时")
    func givesUpAfterTheTimeout() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/slow", .hang)
        let outcome = Collector<ApiError>()
        let call = Task { outcome.append(await failureOf { try await h.api.get("/slow") as Empty }) }
        #expect(await h.clock.waitForSleepers(1))

        await h.clock.advance(by: Timeouts.request - .milliseconds(1))
        #expect(outcome.count == 0)
        #expect(h.transport.sent.count == 1)

        await h.clock.advance(by: .milliseconds(2))
        #expect(await eventually { outcome.count == 1 })
        #expect(outcome.values.first?.status == 0)
        #expect(outcome.values.first?.message == "请求超时，请稍后重试")
        await settle(call)
    }

    @Test("调用方要多久就等多久：比默认短的、比默认长的，都按各自的来")
    func waitsAsLongAsTheCallAsksFor() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/quick", .hang)
        h.transport.stub("POST", "/api/patient", .hang)
        let quick = Collector<ApiError>()
        let patient = Collector<ApiError>()

        let quickCall = Task {
            quick.append(
                await failureOf {
                    try await h.api.get("/quick", options: RequestOptions(timeout: .milliseconds(50))) as Empty
                })
        }
        #expect(await h.clock.waitForSleepers(1))
        await h.clock.advance(by: .milliseconds(49))
        #expect(quick.count == 0)
        await h.clock.advance(by: .milliseconds(2))
        #expect(await eventually { quick.count == 1 })
        #expect(quick.values.first?.message == "请求超时，请稍后重试")
        await settle(quickCall)

        let patientCall = Task {
            patient.append(
                await failureOf {
                    _ =
                        try await h.api.post("/patient", options: RequestOptions(timeout: Timeouts.request * 2))
                        as Empty
                })
        }
        #expect(await h.clock.waitForSleepers(1))
        await h.clock.advance(by: Timeouts.request + .milliseconds(1))
        #expect(patient.count == 0)
        await h.clock.advance(by: Timeouts.request)
        #expect(await eventually { patient.count == 1 })
        #expect(patient.values.first?.message == "请求超时，请稍后重试")
        await settle(patientCall)
    }

    @Test("上传用更长的时限")
    func uploadsGetALongerTimeLimit() async {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/uploads/x/chunks/0", .hang)
        let outcome = Collector<ApiError>()
        let call = Task {
            outcome.append(
                await failureOf { try await h.api.put("/uploads/x/chunks/0", body: .bytes(Data()), options: .upload) })
        }
        #expect(await h.clock.waitForSleepers(1))

        await h.clock.advance(by: Timeouts.upload - .seconds(1))
        #expect(outcome.count == 0)
        await h.clock.advance(by: .seconds(2))

        #expect(await eventually { outcome.count == 1 })
        await settle(call)
    }

    @Test("调用方取消：抛出 CancellationError，既不是失败也不触发任何处理器")
    func lettingTheCallerCancelIsNotAFailure() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/slow", .hang)
        let call = Task { try await h.api.get("/slow") as Empty }
        #expect(await eventually { h.transport.sent.count == 1 })

        call.cancel()

        let outcome = await call.result
        #expect(throws: CancellationError.self) { _ = try outcome.get() }
        #expect(h.unauthorized.count == 0)
        #expect(h.clock.sleeperCount == 0)
    }

    @Test("事先就被取消的调用，请求根本不发出")
    func doesNotEvenSendARequestThatWasCancelledInAdvance() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/x", .ok())
        let call = Task {
            while !Task.isCancelled { await Task.yield() }
            return try await h.api.get("/x") as Empty
        }
        call.cancel()

        let outcome = await call.result

        #expect(throws: CancellationError.self) { _ = try outcome.get() }
        #expect(h.transport.sent.isEmpty)
    }

    @Test("不论怎么结束（成功、失败、断网），都不遗留计时器")
    func leavesNoTimerRunningHoweverACallEnded() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/a", .ok())
        h.transport.stub("GET", "/api/b", .apiFailure(status: 500, message: "boom"))
        h.transport.stub("GET", "/api/c", .failure(URLError(.notConnectedToInternet)))

        _ = try await h.api.get("/a") as Empty
        _ = try? await h.api.get("/b") as Empty
        _ = try? await h.api.get("/c") as Empty

        #expect(h.clock.sleeperCount == 0)
    }
}
