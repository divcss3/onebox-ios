import Foundation
import OneBoxCore
import OneBoxTestSupport

@testable import ToolFund

// 样例基金的名字取自固定名单的写法（`…纳斯达克100ETF`），数字都是编出来的，不取自真实行情。

/// etfItem 造一只基金；没特别指定的字段取一组彼此说得通的默认值。
func etfItem(
    code: String = "000000", exchange: String = "SZ", name: String = "某某纳斯达克100ETF",
    baseNav: Double? = 1.5, baseNavDate: String = "2025-12-31", nav: Double? = 1.6, navDate: String = "2026-10-22",
    price: Double? = 1.7, iopv: Double? = 1.6, quoteTime: String = "2026-10-23 16:15:00",
    growth: Double? = 6.67, premium: Double? = 6.25, real: Double? = 0.42, totalFee: Double? = 0.6,
    rank: Int? = nil, awards: [EtfAward] = []
) -> EtfItem {
    EtfItem(
        code: code, symbol: "\(code).\(exchange)", name: name, baseNav: baseNav, baseNavDate: baseNavDate, nav: nav,
        navDate: navDate, price: price, iopv: iopv, quoteTime: quoteTime, growthPct: growth, premiumPct: premium,
        realPct: real, mgmtFeePct: nil, custodyFeePct: nil, totalFeePct: totalFee, rank: rank, awards: awards)
}

/// etfBlank 造一只什么数都没取到的基金：对应后端一只基金的所有上游都失败时的样子。
func etfBlank(code: String, name: String = "某某纳斯达克100ETF") -> EtfItem {
    etfItem(
        code: code, name: name, baseNav: nil, baseNavDate: "", nav: nil, navDate: "", price: nil, iopv: nil,
        quoteTime: "", growth: nil, premium: nil, real: nil, totalFee: nil)
}

/// 三只基金：博时含金量最高，大成溢价最低、净值日比整体早一天，嘉实与大成费率并列最低。
func sampleEtfItems() -> [EtfItem] {
    [
        etfItem(
            code: "159501", name: "嘉实纳斯达克100ETF", baseNav: 1.6636, nav: 1.8208, growth: 9.45, premium: 17.63,
            real: -8.18, totalFee: 0.6, rank: 3, awards: [.lowestFee]),
        etfItem(
            code: "513390", exchange: "SH", name: "博时纳斯达克100ETF", baseNav: 1.9887, nav: 2.1752, growth: 9.38,
            premium: 10.21, real: -0.83, totalFee: 0.65, rank: 1, awards: [.bestReal]),
        etfItem(
            code: "159513", name: "大成纳斯达克100ETF", baseNav: 1.4863, nav: 1.6148, navDate: "2026-10-21", growth: 8.65,
            premium: 9.91, real: -1.27, totalFee: 0.6, rank: 2, awards: [.lowestPremium, .lowestFee]),
    ]
}

func sampleEtfSnapshot(
    items: [EtfItem]? = nil, warnings: [String] = [], baseDate: String = "2025-12-31", navDate: String = "2026-10-22",
    quoteTime: String = "2026-10-23 16:15:00"
) -> EtfSnapshot {
    EtfSnapshot(
        generatedAt: "2026-10-24 18:30:00", baseDate: baseDate, navDate: navDate, quoteTime: quoteTime,
        items: items ?? sampleEtfItems(), warnings: warnings)
}

/// ScriptedEtfAPI 是按剧本回答的假接口：能停在半路，也能记下被问了几次。
@MainActor
final class ScriptedEtfAPI: FundEtfAPI {
    var answer: () -> Result<EtfSnapshot, ApiError> = { .success(sampleEtfSnapshot()) }
    var throwsCancellation = false
    let hold = Hold()
    /// firstCallHold 只拦第一次请求：让第二次先回来，才能验证迟到的旧答案不会盖掉新的。
    let firstCallHold = Hold()

    private(set) var calls = 0

    func etf() async throws -> EtfSnapshot {
        calls += 1
        let result = answer()
        if calls == 1 { await firstCallHold.wait() }
        await hold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }
}

let etfFailure = ApiError(status: 502, message: "取不到纳指 ETF 数据，请稍后再试")
