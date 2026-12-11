import Foundation
import OneBoxCore

// 流水的读取与各个写操作。写操作失败要让人看见原因：表单弹层把原因写在弹层里，页面上的按钮走 `ToolContext.perform` 弹提示，
// 所以这里一律把错误原样抛出，不自己弹。写成功之后页面会重读持仓，所以只有记交易要用到回答（提示里要写交易日与是否待确认）。

/// FundTransactionsAPI 是一只基金的流水读取。
public protocol FundTransactionsAPI: Sendable {
    func transactions(fundID: Int) async throws -> [FundTransaction]
}

/// FundManageAPI 是对基金的各种改动。
public protocol FundManageAPI: Sendable {
    /// addFund 添加一只基金；服务器要现查名称与净值，所以比一般请求慢。
    func addFund(_ input: AddFundInput) async throws
    func updateFund(id: Int, _ input: UpdateFundInput) async throws
    func calibrate(id: Int, _ input: CalibrateInput) async throws
    /// recordTrade 记一笔买入或卖出，回答里有这笔流水的交易日与状态。
    func recordTrade(id: Int, _ input: RecordTradeInput) async throws -> RecordTradeResult
    func deleteTransaction(id: Int) async throws
    func archive(id: Int) async throws
    func restore(id: Int) async throws
    /// remove 彻底删除：只允许已归档的基金，连历史一起没。
    func remove(id: Int) async throws
}

extension LiveFundAPI: FundTransactionsAPI, FundManageAPI {
    /// slowTimeout 给添加基金与记交易：前者要现查基金名称与净值，后者要换算份额，都比一般请求慢；与 Web 的 `timeoutMs: 60_000` 一致。
    static let slowTimeout: Duration = .seconds(60)

    public func transactions(fundID: Int) async throws -> [FundTransaction] {
        try await client.get("/fund/funds/\(fundID)/transactions")
    }

    public func addFund(_ input: AddFundInput) async throws {
        try await client.post("/fund/funds", body: try .json(input), options: RequestOptions(timeout: Self.slowTimeout))
    }

    public func updateFund(id: Int, _ input: UpdateFundInput) async throws {
        try await client.put("/fund/funds/\(id)", body: try .json(input))
    }

    public func calibrate(id: Int, _ input: CalibrateInput) async throws {
        try await client.post("/fund/funds/\(id)/calibrate", body: try .json(input))
    }

    public func recordTrade(id: Int, _ input: RecordTradeInput) async throws -> RecordTradeResult {
        try await client.post(
            "/fund/funds/\(id)/transactions", body: try .json(input), options: RequestOptions(timeout: Self.slowTimeout)
        )
    }

    public func deleteTransaction(id: Int) async throws {
        try await client.delete("/fund/transactions/\(id)")
    }

    public func archive(id: Int) async throws {
        try await client.post("/fund/funds/\(id)/archive", body: try .json(EmptyBody()))
    }

    public func restore(id: Int) async throws {
        try await client.post("/fund/funds/\(id)/restore", body: try .json(EmptyBody()))
    }

    public func remove(id: Int) async throws {
        try await client.delete("/fund/funds/\(id)")
    }
}

/// EmptyBody 是归档与恢复的请求体 `{}`：Web 也发一个空对象，服务器按 JSON 读，不发会读不出来。
private struct EmptyBody: Encodable {}
