import Foundation
import OneBoxCore

/// ClashStat 是流量区的一格：下载、上传或连接数。
struct ClashStat: Equatable, Identifiable {
    enum Kind: String, Sendable { case down, up, connections }

    let kind: Kind
    let label: String
    let value: String
    let note: String

    var id: String { kind.rawValue }
}

/// 页面怎么读一份状态：把 Web 的 `ClashView.vue` 里那些 `computed` 做成纯函数，不碰界面也能测。
extension ClashState {
    /// globalGroup 是内核自带的总选择器：全局模式下流量只看它。
    static let globalGroup = "GLOBAL"

    /// knownMode 是页面认得的模式；内核有别的模式（如 script）时为 nil，页面不让切。
    var knownMode: ClashMode? { ClashMode(rawValue: mode) }

    /// kernelSummary 是内核的版本与端口，缺的项不写。
    var kernelSummary: String {
        [version, ClashFormat.portText(mixed: mixedPort, http: httpPort, socks: socksPort)]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// controllerLine 是控制接口在哪里；Web 把它和上面连成一句，手机上单独成行：网址又长又不该被拦腰折断。
    var controllerLine: String {
        controller.isEmpty ? "" : ClashMessages.controllerPrefix + controller
    }

    /// kernelParts 是内核信息一项一行的写法：大字号下两行也放不下，就一项一行地排。
    var kernelParts: [String] {
        [version, ClashFormat.portText(mixed: mixedPort, http: httpPort, socks: socksPort), controllerLine]
            .filter { !$0.isEmpty }
    }

    /// modeNote 说明此刻的模式是什么意思；页面不认识的模式明说「不能切换它」。
    var modeNote: String {
        knownMode?.note ?? ClashMessages.modeNoteUnknown(mode)
    }

    /// visibleGroups 是页面上摆出来的代理组：全局模式下只有 GLOBAL 起作用，别的组选了也不会影响流量，不放出来免得误导；
    /// 其余模式下 GLOBAL 反而是多余的。
    var visibleGroups: [ClashGroup] {
        mode == ClashMode.global.rawValue
            ? groups.filter { $0.name == Self.globalGroup } : groups.filter { $0.name != Self.globalGroup }
    }

    /// groupsNote 是代理组上方的一句提醒：全局与直连模式下，下面的选择不一定起作用。
    var groupsNote: String {
        switch knownMode {
        case .global: ClashMessages.groupsNoteGlobal
        case .direct: ClashMessages.groupsNoteDirect
        default: ""
        }
    }

    /// subscriptionLine 是订阅那一行字；没有订阅源时为空。
    var subscriptionLine: String { ClashFormat.describeSubscription(subscription) }

    /// subscriptionMissing 为真说明填了订阅地址、内核里却没有接收订阅的地方（部署脚本没运行过）：节点不会更新，得说清楚怎么办。
    var subscriptionMissing: Bool { subscription.configured && !subscription.provider }

    /// hasSubscriptionBlock 决定订阅那一块要不要出现：有订阅源，或者有话要说（失败原因、设置警告、没接入）。
    var hasSubscriptionBlock: Bool {
        subscription.provider || !subscription.error.isEmpty || !subscription.warning.isEmpty || subscriptionMissing
    }

    /// stats 是流量区的三格；流量读不到时一格也没有。速率没算出来（第一次读、计数回绕、中间断过）写破折号。
    func stats(rate: ClashRate?) -> [ClashStat] {
        guard let traffic else { return [] }
        return [
            ClashStat(
                kind: .down, label: ClashMessages.statDown, value: ClashFormat.rate(rate?.down),
                note: ClashMessages.cumulative(ClashFormat.size(Double(traffic.downloadTotal)))),
            ClashStat(
                kind: .up, label: ClashMessages.statUp, value: ClashFormat.rate(rate?.up),
                note: ClashMessages.cumulative(ClashFormat.size(Double(traffic.uploadTotal)))),
            ClashStat(
                kind: .connections, label: ClashMessages.statConnections, value: String(traffic.connections),
                note: ClashMessages.connectionsNote),
        ]
    }
}

extension ClashGroup {
    /// kindName 是类型的中文名。
    var kindName: String { ClashFormat.groupKind(type) }

    /// currentName 是此刻在用的节点；没有（比如负载均衡组）写破折号。
    var currentName: String { now.isEmpty ? Format.noFigure : now }

    /// isPinned 表示它的当前节点是被手动钉住的（Fallback 与 URLTest 组）。
    var isPinned: Bool { !fixed.isEmpty }

    /// summary 是组的一句话：类型、此刻在用的节点，被钉住的再加「（已固定）」。
    var summary: String {
        "\(kindName) · \(ClashMessages.current(currentName))\(isPinned ? ClashMessages.pinnedMark : "")"
    }
}
