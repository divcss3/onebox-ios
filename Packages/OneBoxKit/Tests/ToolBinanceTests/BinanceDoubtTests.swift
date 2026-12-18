import Foundation
import OneBoxCore
import Testing

@testable import ToolBinance

/// 一次下单类操作失败之后，是不是「不知道有没有执行」，对齐 Web `BinanceView.vue` 的 `uncertaintyOf`。
/// 「不知道」和「一定没执行」必须分开：前者让人以为失败了再点一次，就可能多下一单。
struct BinanceDoubtTests {
    private let unsure = "不确定这次操作有没有被云服务接收。请先看页面上的持仓和挂单有没有变化，不要重复点击。"

    @Test("云服务自己说不确定、OneBox 说回应不明确：原话留在屏幕上")
    func theUncertainCodesKeepTheirWords() {
        for code in ["cloud_unconfirmed", "cloud_failed", "unconfirmed"] {
            #expect(BinanceDoubt.message(for: refusal(502, code, unsure)) == unsure, "\(code) 是不确定")
        }
    }

    @Test("确定没执行的代号（没发出去、签名被拒、版本太旧、业务拒绝）不算不确定")
    func theCertainCodesAreNotUncertain() {
        let codes = [
            "cloud_unreachable", "cloud_rejected", "cloud_outdated", "stale_data", "entry_pending", "tp_out_of_range",
            "one_way_mode", "insufficient_margin", "not_configured",
        ]
        for code in codes {
            #expect(BinanceDoubt.message(for: refusal(409, code, "被拒绝了")) == "", "\(code) 一定没执行")
        }
        // 即使状态码是 5xx：有代号就听代号的，没发出去就是没发出去。
        #expect(BinanceDoubt.message(for: refusal(502, "cloud_unreachable", "没有发出去，这次操作没有执行。")) == "")
        #expect(BinanceDoubt.message(for: refusal(502, "cloud_outdated", "云服务版本比 OneBox 旧")) == "")
    }

    @Test("没连上或等得太久（状态 0）：请求可能已经到了云服务，不确定")
    func aLostConnectionIsUncertain() {
        let timeout = ApiError(status: 0, message: "请求超时，请稍后重试")
        #expect(BinanceDoubt.message(for: timeout) == BinanceMessages.noAnswer)
    }

    @Test("请求被取消（页面被换掉）：已经发出去的单仍可能到达，不确定")
    func cancellationIsUncertain() {
        #expect(BinanceDoubt.message(for: CancellationError()) == BinanceMessages.noAnswer)
    }

    @Test("没有代号的 5xx 多半是网关的错误页：请求可能已经到了，不确定")
    func aGatewayErrorPageIsUncertain() {
        for status in [500, 502, 503, 504] {
            #expect(
                BinanceDoubt.message(for: ApiError(status: status, message: "服务暂时不可用（HTTP \(status)）"))
                    == BinanceMessages.noAnswer)
        }
    }

    @Test("没有代号的 4xx 是被拒绝了：一定没执行")
    func anOrdinaryRefusalIsCertain() {
        for status in [400, 401, 403, 404, 409, 422, 429] {
            #expect(BinanceDoubt.message(for: ApiError(status: status, message: "被拒绝了")) == "", "\(status)")
        }
    }

    @Test("2xx 却读不懂回应：云服务多半已经执行了，所以不确定（Web 把它当作确定没执行，这里更谨慎）")
    func anUnreadableSuccessIsUncertain() {
        let unreadable = ApiError(status: 200, message: Messages.unrecognisedResponse)
        #expect(BinanceDoubt.message(for: unreadable) == BinanceMessages.noAnswer)
    }

    @Test("不是服务器的回应（比如请求体没编出来）：根本没发出去，不是不确定")
    func aLocalFailureIsCertain() {
        struct Boom: Error {}
        #expect(BinanceDoubt.message(for: Boom()) == "")
    }

    @Test("代号不是字符串、是空串或没有 data：按没有代号处理")
    func oddCodesAreIgnored() {
        #expect(
            BinanceDoubt.message(for: ApiError(status: 409, message: "被拒绝了", data: ["code": JSONValue.number(5)]))
                == "")
        #expect(
            BinanceDoubt.message(for: ApiError(status: 502, message: "坏网关", data: ["code": JSONValue.string("")]))
                == BinanceMessages.noAnswer)
        #expect(
            BinanceDoubt.message(for: ApiError(status: 502, message: "坏网关", data: ["other": JSONValue.string("x")]))
                == BinanceMessages.noAnswer)
        #expect(BinanceDoubt.message(for: ApiError(status: 409, message: "被拒绝了", data: nil)) == "")
    }
}
