import Foundation
import OneBoxCore

/// BinanceDoubt 判断一次下单类操作失败之后，是不是不知道它有没有执行，逐条对应 Web `BinanceView.vue` 的 `uncertaintyOf`。
/// 「不知道」和「一定没执行」必须分开：前者让人以为失败了再点一次，就可能多下一单。
public enum BinanceDoubt {
    /// uncertainCodes 是云服务自己说「不确定」的几种代号；OneBox 回的 `cloud_failed` 也一样：回应不明确，就不能当作没执行。
    /// 别的代号（`cloud_unreachable` 没发出去、`cloud_rejected` 签名被拒、`cloud_outdated` 解码就被拒，还有云服务的各种业务拒绝）
    /// 都是确定没执行。
    static let uncertainCodes: Set<String> = ["cloud_unconfirmed", "cloud_failed", "unconfirmed"]

    /// message 是要对用户说的话；空串表示这次操作一定没有执行。
    public static func message(for error: any Error) -> String {
        // 请求被取消时，已经发出去的单仍可能到达云服务。
        if error is CancellationError { return BinanceMessages.noAnswer }
        // 不是服务器的回应（比如请求体没编出来）：根本没有发出去。
        guard let error = error as? ApiError else { return "" }
        // 没连上或等得太久：请求可能已经到了云服务。
        if error.isNetwork { return BinanceMessages.noAnswer }
        if let code = error.data?["code"]?.stringValue, !code.isEmpty {
            return uncertainCodes.contains(code) ? error.message : ""
        }
        // 没有代号的 5xx 多半是中间的网关替我们回的错误页：请求可能已经到了云服务。
        // 2xx 却读不懂回应也一样，云服务多半已经执行了；Web 把这种情况当作确定没执行，这里更谨慎。
        return error.status >= 500 || (200..<300).contains(error.status) ? BinanceMessages.noAnswer : ""
    }
}
