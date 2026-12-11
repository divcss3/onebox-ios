import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// PresetsModel 是「常用违法地址」弹层的状态，逻辑对应 Web 的 `PresetsDialog.vue`：新增放在最前面，修改就地换掉，
/// 删除要点两次（删掉就找不回来了），同一刻只处理一条。
/// 失败的原因（「已经有同样的预设地址了」）写在弹层里：弹层盖住了提示；输入框里的内容留着，改一改可以再试。
@MainActor @Observable
public final class PresetsModel {
    public private(set) var items: [WeizhangPreset]
    /// draft 是「新增地址」输入框里的内容。
    public var draft = ""
    public private(set) var adding = false
    /// editingID 是正在改的那一条；0 是没有（服务器给的编号都不小于 1）。
    public private(set) var editingID = 0
    public var editDraft = ""
    /// confirmingID 是点过一次「删除」、等着确认的那一条。
    public private(set) var confirmingID = 0
    /// busyID 是请求在路上的那一条。
    public private(set) var busyID = 0
    public private(set) var failure: String?

    private let api: any WeizhangPresetsAPI
    private let toasts: ToastCenter

    public init(items: [WeizhangPreset] = [], api: any WeizhangPresetsAPI, toasts: ToastCenter) {
        self.items = items
        self.api = api
        self.toasts = toasts
    }

    /// replace 用服务器此刻的列表换掉手里的（页面刚读到）。
    public func replace(with presets: [WeizhangPreset]) {
        items = presets
    }

    public var canAdd: Bool { !adding && !WeizhangFormat.trimmed(draft).isEmpty }

    public func add() async {
        let address = WeizhangFormat.trimmed(draft)
        guard !adding, !address.isEmpty else { return }
        adding = true
        failure = nil
        defer { adding = false }
        do {
            let created = try await api.addPreset(address: address)
            items.insert(created, at: 0)
            draft = ""
        } catch {
            record(error)
        }
    }

    public func startEdit(_ preset: WeizhangPreset) {
        confirmingID = 0
        failure = nil
        editingID = preset.id
        editDraft = preset.address
    }

    public func cancelEdit() {
        editingID = 0
    }

    public func saveEdit(_ preset: WeizhangPreset) async {
        let address = WeizhangFormat.trimmed(editDraft)
        guard busyID == 0, !address.isEmpty else { return }
        if address == preset.address {
            editingID = 0
            return
        }
        busyID = preset.id
        failure = nil
        defer { busyID = 0 }
        do {
            let updated = try await api.updatePreset(id: preset.id, address: address)
            items = items.map { $0.id == updated.id ? updated : $0 }
            editingID = 0
        } catch {
            record(error)
        }
    }

    /// remove 要点两次：第一次只是进入确认；第二次才真的删。
    public func remove(_ preset: WeizhangPreset) async {
        guard busyID == 0 else { return }
        if confirmingID != preset.id {
            confirmingID = preset.id
            return
        }
        busyID = preset.id
        failure = nil
        defer { busyID = 0 }
        do {
            try await api.removePreset(id: preset.id)
            items.removeAll { $0.id == preset.id }
            confirmingID = 0
            toasts.success(WeizhangMessages.deleted)
        } catch {
            record(error)
        }
    }

    public func cancelConfirm() {
        confirmingID = 0
    }

    /// record 把失败写下来；取消不是失败，被门禁挡下（`请先登录`）也不说：认证流程会接手。
    private func record(_ error: any Error) {
        if Task.isCancelled || error is CancellationError || isGateRefusal(error) { return }
        failure = describeError(error)
    }
}
