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

    /// placeholder 在值要从别处来时才有：密钥是要从别处复制来的东西；带候选项的字段（模型名）没有值时，
    /// 一个只有箭头的空框看不出能做什么，提示一声可以选、也可以直接写。
    public var placeholder: String {
        if kind == .secret { return SystemMessages.paste(label) }
        return isListed ? SystemMessages.pickOrType : ""
    }

    /// isMono 为真时输入框用等宽字体显示密钥与网址。
    public var isMono: Bool { kind == .secret }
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

}

/// BalancePresentation 把余额接口的一项项数字排成余额卡上的主副文案，对齐 Web `GroupBalance.vue`。
enum BalancePresentation {
    static func primaryValue(in items: [BalanceEntry]) -> String {
        guard !items.isEmpty else { return "" }
        let preferred = items.first { $0.label == "总余额" || $0.label == "剩余额度" }
        return (preferred ?? items[0]).value
    }

    /// secondarySegments 是金额下面的几段明细；一行放不下时界面一段一行，免得把「赠送」拆在两行。
    static func secondarySegments(groupID: String, items: [BalanceEntry]) -> [String] {
        if groupID == "deepseek" {
            let topup = items.first { $0.label == "充值" }?.value ?? ""
            let bonus = items.first { $0.label == "赠送" }?.value ?? ""
            if topup.isEmpty, bonus.isEmpty { return [] }
            return ["充值 \(topup)", "赠送 \(bonus)"]
        }
        let rest = items.filter { $0.label != "总余额" && $0.label != "剩余额度" }
        return rest.map { "\($0.label) \($0.value)" }
    }

    static func secondaryText(groupID: String, items: [BalanceEntry]) -> String {
        secondarySegments(groupID: groupID, items: items).joined(separator: "\u{3000}")
    }
}
