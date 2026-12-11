import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFund

// 样例数据都是明显编出来的（`示例…`、`00000x`），不取自真实持仓。

/// sampleTransaction 造一笔流水。
func sampleTransaction(
    id: Int = 1, kind: String = "buy", status: String = "confirmed", tradeDate: String = "2026-12-07",
    amount: Double? = 100, shares: Double? = 66.6667, nav: Double? = 1.5
) -> FundTransaction {
    FundTransaction(
        id: id, kind: kind, status: status, tradeDate: tradeDate, amount: amount, shares: shares, nav: nav,
        createdAt: "2026-12-07T06:45:00Z")
}

func sampleTradeResult(status: String = "pending", date: String = "2026-12-08") -> RecordTradeResult {
    RecordTradeResult(transaction: sampleTransaction(status: status, tradeDate: date), fund: sampleFund())
}

/// ScriptedManageAPI 是按剧本回答的假接口：记下被调用的每一次，写操作可以让它失败或停在半路。
@MainActor
final class ScriptedManageAPI: FundTransactionsAPI, FundManageAPI {
    enum Call: Equatable {
        case transactions(Int)
        case addFund(AddFundInput)
        case updateFund(Int, UpdateFundInput)
        case calibrate(Int, CalibrateInput)
        case recordTrade(Int, RecordTradeInput)
        case deleteTransaction(Int)
        case archive(Int)
        case restore(Int)
        case remove(Int)
    }

    private(set) var calls: [Call] = []
    /// writeFailure 非空时所有写操作抛它；读流水用 `transactionsAnswer`。
    var writeFailure: (any Error)?
    var transactionsAnswer: () -> Result<[FundTransaction], any Error> = { .success([]) }
    var tradeResult = sampleTradeResult()
    let hold = Hold()
    /// firstReadHold 只拦第一次读流水：让第二次先回来，验证迟到的旧答案不会盖掉新的。
    let firstReadHold = Hold()
    /// secondReadHold 只拦第二次读流水：验证「重试」一开始就回到加载中。
    let secondReadHold = Hold()
    private var reads = 0

    var writes: [Call] { calls.filter { if case .transactions = $0 { false } else { true } } }

    func transactions(fundID: Int) async throws -> [FundTransaction] {
        calls.append(.transactions(fundID))
        reads += 1
        let answer = transactionsAnswer()
        if reads == 1 { await firstReadHold.wait() }
        if reads == 2 { await secondReadHold.wait() }
        return try answer.get()
    }

    func addFund(_ input: AddFundInput) async throws { try await write(.addFund(input)) }
    func updateFund(id: Int, _ input: UpdateFundInput) async throws { try await write(.updateFund(id, input)) }
    func calibrate(id: Int, _ input: CalibrateInput) async throws { try await write(.calibrate(id, input)) }

    func recordTrade(id: Int, _ input: RecordTradeInput) async throws -> RecordTradeResult {
        try await write(.recordTrade(id, input))
        return tradeResult
    }

    func deleteTransaction(id: Int) async throws { try await write(.deleteTransaction(id)) }
    func archive(id: Int) async throws { try await write(.archive(id)) }
    func restore(id: Int) async throws { try await write(.restore(id)) }
    func remove(id: Int) async throws { try await write(.remove(id)) }

    private func write(_ call: Call) async throws {
        calls.append(call)
        await hold.wait()
        if let writeFailure { throw writeFailure }
    }
}

/// 后端写入失败的原话。
let writeFailure = ApiError(status: 500, message: "基金服务暂时无法保存")

/// fundContext 造一份工具上下文：接口默认是没有任何桩的，页面级的写操作测试不经过网络，只要提示中心。
@MainActor
func fundContext(toasts: ToastCenter = ToastCenter()) -> ToolContext {
    ToolContext(
        api: APIHarness().api,
        identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
        server: ServerInfo(address: ServerAddress("https://box.example.test")!),
        tools: [], toasts: toasts)
}

/// toastTexts 取出某一类提示的全部文字。
@MainActor
func toastTexts(_ toasts: ToastCenter, _ kind: ToastCenter.Kind) -> [String] {
    toasts.toasts.filter { $0.kind == kind }.map(\.message)
}

/// Counter 数「写成功之后」被调用了几次。
@MainActor
final class Counter {
    private(set) var value = 0
    func bump() { value += 1 }
}
