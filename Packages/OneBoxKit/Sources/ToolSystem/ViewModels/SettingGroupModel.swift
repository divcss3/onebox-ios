import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// SettingGroupModel 管一组设置：整组草稿与一次保存、有余额的组多一个余额，能发测试的组多一个测试。
///
/// 余额与候选项是向第三方现查的，走进这一组（`start`）才查；保存让这一组的密钥变了之后才重查。
@MainActor @Observable
public final class SettingGroupModel: Identifiable {
    public private(set) var group: SettingGroup
    public private(set) var fields: [SettingFieldModel]
    public private(set) var balance: BalanceModel?
    public private(set) var test: GroupTestModel?

    public private(set) var fieldErrors: [String: String] = [:]
    public private(set) var groupError = ""
    public private(set) var isSaving = false

    private let api: any SystemAPI
    private let toasts: ToastCenter
    private let onUpdated: @MainActor (SettingsPayload) -> Void
    @ObservationIgnored private var started = false

    public nonisolated let id: String

    public init(
        group: SettingGroup, api: any SystemAPI, toasts: ToastCenter,
        onUpdated: @escaping @MainActor (SettingsPayload) -> Void
    ) {
        id = group.id
        self.group = group
        self.api = api
        self.toasts = toasts
        self.onUpdated = onUpdated
        fields = group.settings.map { SettingFieldModel(setting: $0, api: api) }
        balance = group.balance ? BalanceModel(groupID: group.id, title: group.title, api: api) : nil
        test = group.test ? GroupTestModel(groupID: group.id, api: api) : nil
    }

    public var hasDefault: Bool { group.settings.contains { !$0.defaultValue.isEmpty } }

    public var dirty: Bool {
        fields.contains { field in
            field.trimmed != field.setting.value
        }
    }

    public var canRestoreDefault: Bool {
        guard hasDefault else { return false }
        return fields.contains { field in
            guard !field.setting.defaultValue.isEmpty else { return false }
            return field.trimmed != field.setting.defaultValue
        }
    }

    public var formDisabled: Bool { isSaving }

    public func draft(for key: String) -> String {
        fields.first { $0.id == key }?.draft ?? ""
    }

    public func field(for key: String) -> SettingFieldModel? {
        fields.first { $0.id == key }
    }

    public func error(for key: String) -> String {
        fieldErrors[key] ?? ""
    }

    public func setDraft(_ key: String, value: String) {
        guard let field = field(for: key) else { return }
        field.draft = value
        fieldErrors.removeValue(forKey: key)
        groupError = ""
    }

    /// restoreDefaults 只改草稿，不发请求；保存才生效。
    public func restoreDefaults() {
        for field in fields where !field.setting.defaultValue.isEmpty {
            field.draft = field.setting.defaultValue
        }
        fieldErrors = [:]
        groupError = ""
    }

    /// save 一次提交本组改过的字段（`set` 与 `reset`），成功后用响应对齐草稿。
    public func save() async {
        guard !isSaving, dirty else { return }
        guard let change = buildChange() else { return }
        isSaving = true
        fieldErrors = [:]
        groupError = ""
        let payload: SettingsPayload
        do {
            payload = try await api.update(change)
        } catch is CancellationError {
            isSaving = false
            return
        } catch  where isGateRefusal(error) {
            isSaving = false
            return
        } catch {
            isSaving = false
            let split = SettingErrors.splitSaveFailure(error, settings: group.settings)
            fieldErrors = split.fieldErrors
            groupError =
                split.groupError.isEmpty
                ? (split.fieldErrors.isEmpty ? describeError(error) : "")
                : split.groupError
            return
        }
        isSaving = false
        syncDrafts(from: payload, keys: keysTouched(in: change))
        adoptSavedGroup(from: payload)
        toasts.success(SystemMessages.saved)
        onUpdated(payload)
    }

    public func start() {
        guard !started else { return }
        started = true
        queryEverything()
    }

    func adopt(_ next: SettingGroup) {
        let changedCredential = next.credential != group.credential
        let existing = Dictionary(fields.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        fields = next.settings.map { item in
            if let model = existing[item.key] {
                model.adopt(item)
                return model
            }
            return SettingFieldModel(setting: item, api: api)
        }
        if next.balance {
            balance = balance ?? BalanceModel(groupID: next.id, title: next.title, api: api)
        } else {
            balance = nil
        }
        if next.test {
            test = test ?? GroupTestModel(groupID: next.id, api: api)
        } else {
            test = nil
        }
        group = next
        if changedCredential, started { queryEverything() }
    }

    private func buildChange() -> SettingsChange? {
        var values: [String: String] = [:]
        var resets: [String] = []
        for field in fields {
            let raw = field.draft
            let trimmed = field.trimmed
            if trimmed == field.setting.value { continue }
            if trimmed.isEmpty || (!field.setting.defaultValue.isEmpty && trimmed == field.setting.defaultValue) {
                resets.append(field.setting.key)
            } else {
                values[field.setting.key] = raw
            }
        }
        if values.isEmpty, resets.isEmpty { return nil }
        return SettingsChange(values: values.isEmpty ? nil : values, resets: resets.isEmpty ? nil : resets)
    }

    private func keysTouched(in change: SettingsChange) -> [String] {
        (change.values.map { Array($0.keys) } ?? []).sorted() + (change.resets ?? [])
    }

    private func syncDrafts(from payload: SettingsPayload, keys: [String]) {
        guard let refreshed = payload.groups.first(where: { $0.id == group.id }) else { return }
        for item in refreshed.settings where keys.contains(item.key) {
            field(for: item.key)?.draft = item.value
        }
    }

    private func adoptSavedGroup(from payload: SettingsPayload) {
        if let refreshed = payload.groups.first(where: { $0.id == group.id }) {
            adopt(refreshed)
        }
    }

    private func queryEverything() {
        if let balance {
            Task { await balance.load() }
        }
        for field in fields where field.setting.isListed {
            Task { await field.loadChoices() }
        }
    }
}
