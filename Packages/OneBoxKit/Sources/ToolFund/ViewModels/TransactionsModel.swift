import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// TransactionsModel 是「流水」弹层背后的状态，规则对应 Web 的 `TransactionsDialog.vue`：
/// 打开时读这只基金的全部流水，读失败带「重试」；每一笔可以撤销，撤销之后重读，并告诉页面持仓变了。
/// 弹层盖住了页面最外层的提示，所以撤销失败写在弹层里（`failure`），不弹提示。
@MainActor @Observable
public final class TransactionsModel: Identifiable {
    public nonisolated let id = UUID()

    public private(set) var state: LoadState<[FundTransaction]> = .loading
    /// failure 是撤销没成时的原因；下一次撤销开始或重读成功时清掉。
    public private(set) var failure: String?
    /// revokingID 是正在撤销的那一笔：同一刻只撤一笔，撤销途中它所在的行不能再动。
    public private(set) var revokingID: Int?

    private let fundID: Int
    private let reader: any FundTransactionsAPI
    private let writer: any FundManageAPI
    private let toasts: ToastCenter
    private let onChanged: @MainActor () -> Void
    private var generation = 0

    public init(
        fundID: Int, reader: any FundTransactionsAPI, writer: any FundManageAPI, toasts: ToastCenter,
        onChanged: @escaping @MainActor () -> Void
    ) {
        self.fundID = fundID
        self.reader = reader
        self.writer = writer
        self.toasts = toasts
        self.onChanged = onChanged
    }

    /// load 读一次流水；晚发出的读取才算数（撤销之后重读与「重试」可能重叠）。
    public func load() async {
        generation += 1
        let ticket = generation
        state.restart()
        let result: Result<[FundTransaction], any Error>
        do {
            result = .success(try await reader.transactions(fundID: fundID))
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled { return }
            result = .failure(error)
        }
        if Task.isCancelled { return }
        guard ticket == generation else { return }
        state.finish(result)
        if case .loaded = state { failure = nil }
    }

    /// revoke 撤销一笔流水，成功返回 true。同一刻只撤一笔；失败时列表保持原样。
    @discardableResult
    public func revoke(_ transaction: FundTransaction) async -> Bool {
        guard revokingID == nil else { return false }
        revokingID = transaction.id
        failure = nil
        let done: Bool
        do {
            try await writer.deleteTransaction(id: transaction.id)
            done = true
        } catch is CancellationError {
            done = false
        } catch  where isGateRefusal(error) {
            done = false
        } catch {
            failure = describeError(error)
            done = false
        }
        revokingID = nil
        guard done else { return false }
        removeLocally(transaction.id)
        toasts.success(FundManageMessages.revoked)
        onChanged()
        await load()
        return true
    }

    /// removeLocally 先把已撤销的那一笔从列表里拿掉：紧接着的重读万一失败，列表不能还留着一笔已经没了的流水。
    private func removeLocally(_ id: Int) {
        guard case .loaded(let items) = state else { return }
        state = .loaded(items.filter { $0.id != id })
    }
}
