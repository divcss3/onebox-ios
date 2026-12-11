import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// AgentRenameModel 是「重命名会话」弹层背后的状态，规则对应 Web 的 `RenameDialog.vue`：输入框从现在的名字开始，
/// 去掉首尾空白后不能是空的、也不能和现在的名字一样；最长 80 个字符（与服务器的上限一致，由输入框限制）。
/// 保存失败不弹提示（提示盖在弹层后面看不见），原话写在弹层里，输入的内容原样留着，改一改还能再存。
@MainActor @Observable
public final class AgentRenameModel: Identifiable {
    /// maxLength 是名字的字符数上限，与服务器一致。
    public static let maxLength = 80

    public nonisolated let id = UUID()

    public var draft: String
    public private(set) var isSaving = false
    public private(set) var failure: String?

    private let thread: AgentThread
    private let api: any AgentThreadsAPI
    private let toasts: ToastCenter
    private let onRenamed: @MainActor (AgentThread) -> Void

    public init(
        thread: AgentThread, api: any AgentThreadsAPI, toasts: ToastCenter,
        onRenamed: @escaping @MainActor (AgentThread) -> Void
    ) {
        self.thread = thread
        self.api = api
        self.toasts = toasts
        self.onRenamed = onRenamed
        draft = thread.title
    }

    /// next 是要保存的新名字：去掉首尾空白。
    public var next: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// canSave 说明能不能保存：新名字不是空的、和现在的不同、没有正在保存的请求。
    public var canSave: Bool { !next.isEmpty && next != thread.title && !isSaving }

    /// save 保存新名字：成功返回 true，由持有者关掉弹层。同一时刻只发一个请求。
    @discardableResult
    public func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        failure = nil
        defer { isSaving = false }
        let renamed: AgentThread
        do {
            renamed = try await api.rename(id: thread.id, title: next)
        } catch is CancellationError {
            return false
        } catch  where isGateRefusal(error) {
            return false
        } catch {
            failure = describeError(error)
            return false
        }
        toasts.success(AgentMessages.renamed)
        onRenamed(renamed)
        return true
    }
}
