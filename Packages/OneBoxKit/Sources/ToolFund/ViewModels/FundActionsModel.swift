import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// FundActionsModel 管持仓页与详情页上直接做的几件事：撤销待确认的流水、归档、恢复、彻底删除。
/// 它们不在表单弹层里，失败弹一条提示（`ToolContext.perform`）；同一刻只做一件，做的途中其余按钮灰着，对应 Web 各处的 `busy`。
/// 成功后先提示，再让页面重读持仓（不等它读完：归档之后详情页要立刻退回去）。
@MainActor @Observable
public final class FundActionsModel {
    public private(set) var isBusy = false

    private let api: any FundManageAPI
    private let context: ToolContext
    private let onChanged: @MainActor () -> Void

    public init(api: any FundManageAPI, context: ToolContext, onChanged: @escaping @MainActor () -> Void) {
        self.api = api
        self.context = context
        self.onChanged = onChanged
    }

    @discardableResult
    public func revoke(_ item: PendingItem) async -> Bool {
        await run(FundManageMessages.revoked) { try await self.api.deleteTransaction(id: item.id) }
    }

    @discardableResult
    public func archive(_ fund: Fund) async -> Bool {
        await run(FundManageMessages.archived) { try await self.api.archive(id: fund.id) }
    }

    @discardableResult
    public func restore(_ item: ArchivedFund) async -> Bool {
        await run(FundManageMessages.restored) { try await self.api.restore(id: item.id) }
    }

    @discardableResult
    public func remove(_ item: ArchivedFund) async -> Bool {
        await run(FundManageMessages.removed) { try await self.api.remove(id: item.id) }
    }

    /// run 做一件事：忙着就直接忽略；失败的提示由 `ToolContext` 弹；成功之后提示并让页面重读。
    private func run(_ success: String, _ work: () async throws -> Void) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        let done = await context.perform(work) != nil
        isBusy = false
        guard done else { return false }
        context.toasts.success(success)
        onChanged()
        return true
    }
}
