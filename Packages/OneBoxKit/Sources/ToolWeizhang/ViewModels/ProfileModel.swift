import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// ProfileModel 是「举报人资料」弹层的状态，逻辑对应 Web 的 `ProfileDialog.vue`：
/// 每次打开都重新取（资料可能在别处改过，上次没保存的草稿也不该留着），每项一份草稿，起点是已保存的值，
/// 只提交改过的字段：别处刚改过的资料不会被这次保存按旧值盖回去；框里清空的字段按清除处理。
@MainActor @Observable
public final class ProfileModel: Identifiable {
    /// 与 `Identifiable` 配合，让 `.sheet(item:)` 每次新开都是一个新的弹层（页面重绘也不会换掉弹层里的模型）。
    public nonisolated let id = UUID()
    public private(set) var state: LoadState<[WeizhangProfileField]> = .loading
    /// drafts 是每项资料输入框里的内容，键是字段名。
    public var drafts: [String: String] = [:]
    /// failure 是保存失败的原因（服务器的原话）。弹层盖住了提示，所以写在弹层里；填的内容原样留着，改一改可以再存。
    public private(set) var failure: String?
    public private(set) var saving = false

    private let api: any WeizhangProfileAPI
    private let toasts: ToastCenter
    private let onSaved: @MainActor (WeizhangProfileView) -> Void

    public init(
        api: any WeizhangProfileAPI, toasts: ToastCenter, onSaved: @escaping @MainActor (WeizhangProfileView) -> Void
    ) {
        self.api = api
        self.toasts = toasts
        self.onSaved = onSaved
    }

    public var fields: [WeizhangProfileField] { state.value ?? [] }

    /// required 是提交举报必填的几项；optional 是只为查看举报记录而填的几项，与必填的分开摆，免得被当成「还没填完」。
    public var required: [WeizhangProfileField] { fields.filter { !$0.optional } }
    public var optional: [WeizhangProfileField] { fields.filter(\.optional) }

    /// change 是此刻要存的改动：只含改过的字段，两端的空白不算。
    public var change: WeizhangProfileChange {
        var change = WeizhangProfileChange()
        for field in fields {
            let next = WeizhangFormat.trimmed(drafts[field.key] ?? "")
            if next == WeizhangFormat.trimmed(field.value) { continue }
            if next.isEmpty {
                change.clear.append(field.key)
            } else {
                change.set[field.key] = next
            }
        }
        return change
    }

    public var canSave: Bool { !change.isEmpty }

    /// load 取资料；失败写在弹层里并带「重试」。
    public func load() async {
        state = .loading
        failure = nil
        do {
            adopt(try await api.profile())
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            state = .failed(describeError(error))
        }
    }

    /// save 存改动：成功后草稿以服务器给的为准（它存下来的值可能和输入的不完全一样），并告诉页面更新「还缺什么」。
    @discardableResult
    public func save() async -> Bool {
        guard !saving, canSave else { return false }
        saving = true
        failure = nil
        defer { saving = false }
        do {
            let view = try await api.saveProfile(change)
            adopt(view)
            toasts.success(WeizhangMessages.saved)
            onSaved(view)
            return true
        } catch {
            if Task.isCancelled || error is CancellationError || isGateRefusal(error) { return false }
            failure = describeError(error)
            return false
        }
    }

    private func adopt(_ view: WeizhangProfileView) {
        state = .loaded(view.fields)
        drafts = Dictionary(view.fields.map { ($0.key, $0.value) }, uniquingKeysWith: { _, last in last })
    }
}
