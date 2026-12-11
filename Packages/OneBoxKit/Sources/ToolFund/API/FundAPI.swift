import Foundation
import OneBoxCore

// 基金页的接口按用处拆成几个小协议：一个视图模型只依赖它用到的那一个，测试里的假接口也只要实现那几个方法。
// 读取失败由页面就地写出原因并带「重试」，所以读取不单独弹提示。

/// FundsAPI 是持仓列表与汇总的读取。
public protocol FundsAPI: Sendable {
    func funds() async throws -> FundsPayload
}

/// FundHistoryAPI 是收益曲线与盈亏日历的读取。
public protocol FundHistoryAPI: Sendable {
    func history() async throws -> FundHistory
}

/// FundEtfAPI 是纳指 ETF 对比的读取。
public protocol FundEtfAPI: Sendable {
    func etf() async throws -> EtfSnapshot
}

/// LiveFundAPI 走 `APIClient` 调后端。
public struct LiveFundAPI: FundsAPI, FundHistoryAPI, FundEtfAPI {
    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func funds() async throws -> FundsPayload {
        try await client.get("/fund/funds")
    }

    public func history() async throws -> FundHistory {
        try await client.get("/fund/history")
    }

    public func etf() async throws -> EtfSnapshot {
        try await client.get("/fund/etf")
    }
}
