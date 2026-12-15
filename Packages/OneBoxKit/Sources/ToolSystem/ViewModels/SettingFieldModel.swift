import Foundation
import Observation
import OneBoxCore

/// SettingFieldModel 管一个设置项的草稿与候选项；保存由 `SettingGroupModel` 整组一次完成。
@MainActor @Observable
public final class SettingFieldModel: Identifiable {
    public private(set) var setting: SettingItem
    public var draft: String

    public private(set) var choices: [OptionChoice] = []
    public private(set) var choicesState: ChoicesState = .loading
    public private(set) var choiceNote = ""

    private let api: any SystemAPI
    private let choiceGate = LatestGate()

    public nonisolated let id: String

    init(setting: SettingItem, api: any SystemAPI) {
        id = setting.key
        self.setting = setting
        draft = setting.value
        self.api = api
    }

    var trimmed: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    func adopt(_ item: SettingItem) {
        setting = item
    }

    public func pick(_ value: String) {
        draft = value
    }

    public func loadChoices() async {
        guard setting.isListed else { return }
        let ticket = choiceGate.begin()
        choicesState = .loading
        do {
            let payload = try await api.options(setting.optionsFrom)
            guard choiceGate.isCurrent(ticket) else { return }
            choices = payload.options
            choiceNote = payload.message
            choicesState = ChoicesState(payload.state)
        } catch is CancellationError {
            return
        } catch {
            guard choiceGate.isCurrent(ticket) else { return }
            choices = []
            choiceNote = describeError(error)
            choicesState = .failed
        }
    }

    public var menuChoices: [OptionChoice] {
        ChoiceList.menu(choices: choices, draft: draft, state: choicesState)
    }

    public var choicesFailed: Bool { choicesState == .failed }
}
