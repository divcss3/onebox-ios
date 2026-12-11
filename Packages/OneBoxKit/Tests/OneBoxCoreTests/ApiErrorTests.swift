import Foundation
import Testing

@testable import OneBoxCore

@Suite("ApiError 与错误文案")
struct ApiErrorTests {
    @Test("门禁的统一拒绝是 401 加「请先登录」，能被认出来")
    func gateRefusalIsRecognised() {
        #expect(isGateRefusal(ApiError(status: 401, message: "请先登录")))
    }

    @Test("验证码不对也是 401 但话不一样，不能当成门禁拒绝")
    func wrongCodeIsNotGateRefusal() {
        #expect(!isGateRefusal(ApiError(status: 401, message: "验证码不正确或已过期")))
    }

    @Test("别的状态码说同样的话、网络故障、不是 ApiError 的错误、没有错误，都不算门禁拒绝")
    func otherFailuresAreNotGateRefusal() {
        #expect(!isGateRefusal(ApiError(status: 403, message: "请先登录")))
        #expect(!isGateRefusal(ApiError(status: 0, message: "网络连接失败，请检查网络后重试")))
        #expect(!isGateRefusal(URLError(.timedOut)))
        #expect(!isGateRefusal(nil))
    }

    @Test("describeError 照搬服务器的原话")
    func describeErrorUsesTheServersWords() {
        #expect(describeError(ApiError(status: 409, message: "名称已被使用")) == "名称已被使用")
    }

    @Test("describeError 对其他错误只给兜底文案，不泄露内部细节")
    func describeErrorKeepsInternalsToItself() {
        #expect(describeError(URLError(.badURL)) == "出错了，请稍后重试")
        #expect(describeError(CancellationError()) == "出错了，请稍后重试")
        #expect(describeError(nil) == "出错了，请稍后重试")
    }

    @Test("describeError 可以换成调用方自己的兜底文案")
    func describeErrorTakesItsOwnFallback() {
        #expect(describeError(URLError(.badURL), fallback: "保存失败") == "保存失败")
    }

    @Test("ApiError 带着状态码、信封里的 code 与 data")
    func apiErrorCarriesStatusCodeAndData() {
        let error = ApiError(status: 409, code: 409, message: "名称已被使用", data: ["a": 1])

        #expect(error.status == 409)
        #expect(error.code == 409)
        #expect(error.message == "名称已被使用")
        #expect(error.data == ["a": 1])
    }

    @Test("没给 code 时取 HTTP 状态码，没给 data 就是 nil")
    func codeFallsBackToStatusAndDataToNil() {
        let error = ApiError(status: 500, message: "boom")

        #expect(error.code == 500)
        #expect(error.data == nil)
    }

    @Test("status 为 0 表示根本没收到响应")
    func statusZeroMeansNoResponse() {
        #expect(ApiError(status: 0, message: "offline").isNetwork)
        #expect(!ApiError(status: 502, message: "bad gateway").isNetwork)
    }

    @Test("ApiError 的 localizedDescription 就是服务器的话，系统弹窗与日志里不会变成一串英文")
    func localizedDescriptionIsTheMessage() {
        let error: any Error = ApiError(status: 404, message: "记录不存在")

        #expect(error.localizedDescription == "记录不存在")
    }
}
