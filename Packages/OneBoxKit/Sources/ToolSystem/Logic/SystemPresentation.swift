import Foundation
import OneBoxCore

/// GroupSymbol 是各组设置在根页列表里的图标，只为一眼认出是哪一组；服务器新加的、这里不认识的组用齿轮。
enum GroupSymbol {
    static func name(for groupID: String) -> String {
        switch groupID {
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
    /// placeholder 在值要从别处来时才有：密钥是要从别处复制来的东西。
    public var placeholder: String {
        kind == .secret ? SystemMessages.paste(label) : ""
    }

    /// isMono 为真时输入框用等宽字体显示密钥与网址。
    public var isMono: Bool { kind == .secret }
}

extension SettingGroup {
    /// credential 是这一组所有密钥的当前值拼在一起：余额是拿它们去查的，它变了（换了 Key）就要重查。
    /// 只用来比较，不显示。
    public var credential: String {
        settings.filter { $0.kind == .secret }.map(\.value).joined(separator: "\n")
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
        if groupID == "agent" {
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
