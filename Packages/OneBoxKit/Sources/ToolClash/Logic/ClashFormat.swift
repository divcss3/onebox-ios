import Foundation
import OneBoxCore

/// ClashTone 是延迟与状态的语气，界面把它映射到 `success`、`warning`、`danger` 与次要色 Token；
/// 文字本身总是写明结果，颜色不是唯一的信息。
public enum ClashTone: Sendable, Equatable {
    case success, warning, danger, muted
}

extension ClashMode {
    /// label 是模式在分段控件上的名字。
    public var label: String {
        switch self {
        case .rule: ClashMessages.modeRule
        case .global: ClashMessages.modeGlobal
        case .direct: ClashMessages.modeDirect
        }
    }

    /// note 说明这种模式下流量怎么走。
    public var note: String {
        switch self {
        case .rule: ClashMessages.noteRule
        case .global: ClashMessages.noteGlobal
        case .direct: ClashMessages.noteDirect
        }
    }
}

/// ClashFormat 是 Clash 页面上数字与文字的写法，口径逐条对应 Web 的 `format.ts`。
enum ClashFormat {
    /// units 到 TB 为止：累计流量动辄几十 GB，所以比 `Format.size` 常用的单位少 PB——再大就写成几千 TB，与 Web 一致。
    private static let units = ["B", "KB", "MB", "GB", "TB"]

    /// 测速在 300 毫秒内算快，超过 800 毫秒算很慢。
    private static let quickMs = 300
    private static let slowMs = 800

    /// size 写大小或速率：二进制单位、一位小数；不到 1 KB 的取整写 B（速率不一定是整数）。读不到写破折号。
    static func size(_ bytes: Double) -> String {
        guard bytes.isFinite, bytes >= 0 else { return Format.noFigure }
        var value = bytes
        var unit = 0
        // 一位小数下已经够进位的也要进：1023.96 KB 写成 1024.0 KB 不好看，应当写 1.0 MB。
        while rounded(value, unit) >= 1024, unit < units.count - 1 {
            value /= 1024
            unit += 1
        }
        return unit == 0 ? "\(Int(value.rounded())) B" : "\(Format.oneDecimal(value)) \(units[unit])"
    }

    private static func rounded(_ value: Double, _ unit: Int) -> Double {
        unit == 0 ? value.rounded() : Double(Format.oneDecimal(value)) ?? value
    }

    /// rate 写每秒多少；还没有速率（只读到一次）时是破折号。
    static func rate(_ bytesPerSecond: Double?) -> String {
        guard let bytesPerSecond, size(bytesPerSecond) != Format.noFigure else { return Format.noFigure }
        return "\(size(bytesPerSecond))/s"
    }

    /// delay 写测速结果：-1 没测过，0 测了但失败。
    static func delay(_ delay: Int) -> String {
        if delay < 0 { return ClashMessages.delayNever }
        return delay == 0 ? ClashMessages.delayTimeout : "\(delay) ms"
    }

    /// delayTone 是延迟的语气：没测过用次要色（那不是故障），失败和很慢用危险色。
    static func delayTone(_ delay: Int) -> ClashTone {
        if delay < 0 { return .muted }
        if delay == 0 || delay > slowMs { return .danger }
        return delay <= quickMs ? .success : .warning
    }

    /// groupKind 是代理组类型的中文名；不认识的类型原样显示内核的说法，内核没给就写「代理组」。
    static func groupKind(_ type: String) -> String {
        switch type.lowercased() {
        case "selector": ClashMessages.kindSelector
        case "fallback": ClashMessages.kindFallback
        case "urltest": ClashMessages.kindURLTest
        case "loadbalance": ClashMessages.kindLoadBalance
        case "relay": ClashMessages.kindRelay
        default: type.isEmpty ? ClashMessages.kindUnknown : type
        }
    }

    /// problemTitle 是连不上或用不了 Clash 时提示条的标题；具体怎么办由服务器写好的说明讲。
    static func problemTitle(_ problem: String) -> String {
        switch problem {
        case "unreachable": ClashMessages.problemUnreachable
        case "unauthorized": ClashMessages.problemUnauthorized
        case "invalid_url": ClashMessages.problemInvalidURL
        case "failed": ClashMessages.problemFailed
        default: ClashMessages.problemUnknown
        }
    }

    /// portText 写内核在哪些端口上接收代理流量，没开的端口（0）不写。
    static func portText(mixed: Int, http: Int, socks: Int) -> String {
        [
            mixed > 0 ? "混合端口 \(mixed)" : "",
            http > 0 ? "HTTP 端口 \(http)" : "",
            socks > 0 ? "SOCKS 端口 \(socks)" : "",
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
    }

    /// describeSubscription 写订阅那一行字：有几个节点、什么时候更新的、多久自动更新一次；
    /// 还没有节点或没填地址时说明下一步。内核里没有订阅源时什么都不说。
    static func describeSubscription(_ subscription: ClashSubscription) -> String {
        guard subscription.provider else { return "" }
        if subscription.pending {
            return subscription.configured
                ? ClashMessages.subscriptionPendingConfigured : ClashMessages.subscriptionPendingUnconfigured
        }
        var parts = ["订阅 \(subscription.nodes) 个节点"]
        if !subscription.configured {
            parts.append(ClashMessages.subscriptionNoAddress)
        } else if subscription.updatedAt.isEmpty {
            parts.append(ClashMessages.subscriptionNeverPulled)
        } else {
            parts.append("更新于 \(Format.dateTime(subscription.updatedAt))")
            parts.append("每 \(subscription.intervalHours) 小时自动更新")
        }
        return parts.joined(separator: " · ")
    }

    /// subscriptionParts 把订阅那一行按「 · 」切成几段：界面一段一行地排，手机上就不会把「自动更新」这样的词拦腰折断。
    static func subscriptionParts(_ line: String) -> [String] {
        line.isEmpty ? [] : line.components(separatedBy: " · ")
    }
}
