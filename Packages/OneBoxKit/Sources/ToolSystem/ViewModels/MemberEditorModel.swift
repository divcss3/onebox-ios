import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// MemberEditorModel 管「添加成员」与「授权应用」对话框里的输入、勾选与保存，行为对齐 Web 的 `MemberDialog.vue`。
/// 每次打开都造一个新的：不带着上一次敲的字和勾。
@MainActor @Observable
public final class MemberEditorModel: Identifiable {
    /// member 是要改授权的成员；没有就是添加新成员。
    public let member: Member?
    /// apps 是可以授权的应用，顺序就是勾选清单的顺序。
    public let apps: [AssignableApp]
    public var email = ""
    /// chosen 是勾上的应用 id，也包括这个 App 列不出来的（已授权给他的）：保存时它们要原样带上。
    public private(set) var chosen: [String]
    public private(set) var isSaving = false
    /// failure 是保存失败的原因：添加时写在邮箱框下，改授权时写在对话框里；敲的字与勾原样留着，改一改可以再试。
    public private(set) var failure: String?

    private let api: any SystemAPI
    private let toasts: ToastCenter
    private let onSaved: @MainActor (MembersPayload) -> Void

    /// id 给 `sheet(item:)` 认「这是同一个对话框」用；每次打开都是新的。
    public nonisolated let id = UUID()

    public init(
        member: Member?, apps: [AssignableApp], api: any SystemAPI, toasts: ToastCenter,
        onSaved: @escaping @MainActor (MembersPayload) -> Void
    ) {
        self.member = member
        self.apps = apps
        self.api = api
        self.toasts = toasts
        self.onSaved = onSaved
        chosen = member?.apps ?? []
    }

    public var isAdding: Bool { member == nil }
    public var title: String { isAdding ? SystemMessages.addMember : SystemMessages.grantTitle }
    public var submitTitle: String { isAdding ? SystemMessages.add : SystemMessages.save }

    /// trimmedEmail 是去掉首尾空白的邮箱：提交的是它。
    var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// canSubmit 为真时能提交：添加成员要先写邮箱；改授权不要，一个都不勾也行（那是收回全部授权）。
    public var canSubmit: Bool { !isAdding || !trimmedEmail.isEmpty }

    public func isChosen(_ id: String) -> Bool { chosen.contains(id) }

    public func setChosen(_ id: String, _ on: Bool) {
        if on {
            if !chosen.contains(id) { chosen.append(id) }
        } else {
            chosen.removeAll { $0 == id }
        }
    }

    /// granted 是保存时提交的授权，见 `MembersPresentation.granted`。
    var granted: [String] { MembersPresentation.granted(chosen: chosen, listed: apps) }

    /// submit 保存：成功提示「已添加」或「已保存」、把服务器回的名单交给页面，并返回 true（对话框随之关上）；
    /// 失败写在 `failure`，不弹提示，返回 false。会话过期（`请先登录`）交给认证流程，不在这里写。
    @discardableResult
    public func submit() async -> Bool {
        guard !isSaving, canSubmit else { return false }
        isSaving = true
        failure = nil
        defer { isSaving = false }
        let next: MembersPayload
        do {
            if let member {
                next = try await api.setMemberApps(id: member.id, apps: granted)
            } else {
                next = try await api.addMember(email: trimmedEmail, apps: granted)
            }
        } catch is CancellationError {
            return false
        } catch  where isGateRefusal(error) {
            return false
        } catch {
            failure = describeError(error)
            return false
        }
        toasts.success(isAdding ? SystemMessages.added : SystemMessages.saved)
        onSaved(next)
        return true
    }
}
