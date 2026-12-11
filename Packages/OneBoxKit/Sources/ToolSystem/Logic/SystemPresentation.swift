import Foundation
import OneBoxCore

/// ChoicesState 是一个设置项的候选项此刻的状态：还在取，或取到的结果（查到了、还没设 Key、没查成）。
public enum ChoicesState: Sendable, Equatable {
    case loading, ok, noKey, failed

    init(_ state: LookupState) {
        switch state {
        case .ok: self = .ok
        case .noKey: self = .noKey
        case .failed: self = .failed
        }
    }
}

/// GroupSymbol 是各组设置在根页列表里的图标，只为一眼认出是哪一组；服务器新加的、这里不认识的组用齿轮。
enum GroupSymbol {
    static func name(for groupID: String) -> String {
        switch groupID {
        case "deepseek", "openrouter": "sparkles"
        case "backup": "externaldrive.badge.icloud"
        case "tencent-map": "map"
        case "agent": "terminal"
        case "clash": "network"
        case "binance": "bitcoinsign.circle"
        case "bark": "bell.badge"
        case "vnstat": "chart.bar"
        case "meter": "bolt"
        default: "gearshape"
        }
    }
}

extension SettingItem {
    /// isListed 为真时输入框旁多一个候选项菜单。
    public var isListed: Bool { !optionsFrom.isEmpty }

    /// placeholder 只有密钥才有：它是要从别处复制来的东西，没有值时提示一声。
    public var placeholder: String { kind == .secret ? SystemMessages.paste(label) : "" }

    /// hint 是输入框下的提示：有默认值就带上，清空后保存会回到它。
    public var hint: String {
        defaultValue.isEmpty ? description : SystemMessages.hint(description, defaultValue: defaultValue)
    }

    /// clearsToNothing 说明清空后保存会怎样：有默认值回到默认值，没有就是清除。
    public var clearsToNothing: Bool { defaultValue.isEmpty }

    /// canRestoreDefault 为真时界面给出「恢复默认」：保存过值、而且有默认值可回。没有默认值的项只能清空后保存。
    public var canRestoreDefault: Bool { configured && !defaultValue.isEmpty }

    /// status 写谁在什么时候保存过；没保存过的项没有这一行，框里的内容（默认值或空）已经说明了一切。
    public func status(timeZone: TimeZone = .current) -> String? {
        configured ? SystemMessages.updatedBy(updatedBy, at: Format.dateTime(updatedAt, timeZone: timeZone)) : nil
    }
}

extension SettingGroup {
    /// credential 是这一组所有密钥的当前值拼在一起：余额和候选项都是拿它们去查的，它变了（换了 Key）就要重查。
    /// 只用来比较，不显示。
    public var credential: String {
        settings.filter { $0.kind == .secret }.map(\.value).joined(separator: "\n")
    }
}

/// ChoiceList 是候选项菜单与它的状态行怎么写，行为与 Web `SettingField.vue` 里的 `selectOptions`、`choiceStatus` 一致。
enum ChoiceList {
    /// menu 是菜单里的各项：第一项永远是「（未设置）」；现在的值不在候选项里（也不是空）就插在第二项，
    /// 候选项取到了才说「不在候选项里」，还没取到（或取不到）时只是不知道，原样写值。
    static func menu(choices: [OptionChoice], draft: String, state: ChoicesState) -> [OptionChoice] {
        var list = [OptionChoice(value: "", label: SystemMessages.unset)]
        if !draft.isEmpty, !choices.contains(where: { $0.value == draft }) {
            list.append(
                OptionChoice(value: draft, label: state == .ok ? SystemMessages.notInChoices(draft) : draft))
        }
        return list + choices
    }

    /// status 是菜单下的状态行：取的时候说在取；取到了写服务器的说明（降级时有）加项数；取不到就是原因。
    static func status(state: ChoicesState, note: String, count: Int) -> String {
        switch state {
        case .loading: SystemMessages.choicesLoading
        case .ok: SystemMessages.choiceCount(note: note, count: count)
        case .noKey, .failed: note
        }
    }
}
