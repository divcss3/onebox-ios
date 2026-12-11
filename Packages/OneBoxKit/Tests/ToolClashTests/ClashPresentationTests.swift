import Foundation
import OneBoxCore
import Testing

@testable import ToolClash

/// 页面怎么读一份状态：对应 Web 的 `ClashView.vue` 里那些 `computed`。
struct ClashPresentationTests {
    // MARK: 内核与模式

    @Test("内核信息：版本与端口一行、控制接口一行，缺的项不写，也不留多余的分隔符")
    func kernelInfo() {
        let state = onlineState()
        #expect(state.kernelSummary == "v1.19.33 · 混合端口 7890")
        #expect(state.controllerLine == "控制接口 http://127.0.0.1:9090")
        #expect(state.kernelParts == ["v1.19.33", "混合端口 7890", "控制接口 http://127.0.0.1:9090"])

        let ported = onlineState(mixedPort: 7890, httpPort: 7891, socksPort: 7892)
        #expect(ported.kernelSummary == "v1.19.33 · 混合端口 7890 · HTTP 端口 7891 · SOCKS 端口 7892")
        #expect(ported.kernelParts.count == 3, "三个端口合在一项里，大字号下也是一项一行")

        let bare = onlineState(controller: "", mixedPort: 0)
        #expect(bare.kernelSummary == "v1.19.33")
        #expect(bare.controllerLine.isEmpty)
        #expect(bare.kernelParts == ["v1.19.33"])
    }

    @Test("模式的说明；页面不认识的模式明说不能切换它")
    func modeNote() {
        #expect(onlineState(mode: "rule").modeNote == ClashMessages.noteRule)
        #expect(onlineState(mode: "global").modeNote == ClashMessages.noteGlobal)
        #expect(onlineState(mode: "direct").modeNote == ClashMessages.noteDirect)
        #expect(onlineState(mode: "script").modeNote == "当前是 script 模式，这个页面不能切换它。")
        #expect(onlineState(mode: "script").knownMode == nil)
    }

    @Test("三种模式在分段控件上的名字")
    func modeLabels() {
        #expect(ClashMode.allCases.map(\.label) == ["规则", "全局", "直连"])
    }

    // MARK: 代理组

    @Test("规则模式与直连模式藏起 GLOBAL，全局模式只留 GLOBAL")
    func visibleGroups() {
        #expect(onlineState(mode: "rule").visibleGroups.map(\.name) == [failover, picker])
        #expect(onlineState(mode: "direct").visibleGroups.map(\.name) == [failover, picker])
        #expect(onlineState(mode: "global").visibleGroups.map(\.name) == ["GLOBAL"])
    }

    @Test("内核在不认识的模式里：当规则模式处理，GLOBAL 仍藏起")
    func visibleGroupsInAnUnknownMode() {
        #expect(onlineState(mode: "script").visibleGroups.map(\.name) == [failover, picker])
    }

    @Test("全局与直连模式在代理组上方多一句提醒，规则模式没有")
    func groupsNote() {
        #expect(onlineState(mode: "rule").groupsNote.isEmpty)
        #expect(onlineState(mode: "global").groupsNote == ClashMessages.groupsNoteGlobal)
        #expect(onlineState(mode: "direct").groupsNote == ClashMessages.groupsNoteDirect)
    }

    @Test("组的类型名、当前节点与是否被钉住")
    func groupFacts() {
        let group = sampleGroups()[0]
        #expect(group.kindName == "故障转移")
        #expect(group.currentName == hongKong)
        #expect(!group.isPinned)

        let balance = ClashGroup(name: "负载", type: "LoadBalance", now: "", fixed: "", selectable: false, nodes: [])
        #expect(balance.currentName == "—", "负载均衡组没有「当前」节点")
        #expect(balance.kindName == "负载均衡")
        let pinned = ClashGroup(name: "钉住", type: "Fallback", now: tokyo, fixed: tokyo, selectable: true, nodes: [])
        #expect(pinned.isPinned)
    }

    @Test("组的一句话：类型、当前节点，钉住的再加「（已固定）」，没有当前节点写破折号")
    func groupSummary() {
        #expect(sampleGroups()[0].summary == "故障转移 · 当前：\(hongKong)")
        let pinned = ClashGroup(name: "钉住", type: "Fallback", now: tokyo, fixed: tokyo, selectable: true, nodes: [])
        #expect(pinned.summary == "故障转移 · 当前：\(tokyo)（已固定）")
        let balance = ClashGroup(name: "负载", type: "LoadBalance", now: "", fixed: "", selectable: false, nodes: [])
        #expect(balance.summary == "负载均衡 · 当前：—")
    }

    // MARK: 流量

    @Test("流量三格：下载、上传、连接数；累计写在备注里")
    func stats() {
        let rate = ClashRate(up: 1024, down: 3 * 1024 * 1024)
        let stats = onlineState(traffic: sampleTraffic(1, 3 * 1024 * 1024, 5 * 1024 * 1024 * 1024, connections: 12))
            .stats(rate: rate)
        #expect(stats.map(\.kind) == [.down, .up, .connections])
        #expect(stats.map(\.label) == ["下载", "上传", "连接数"])
        #expect(stats.map(\.value) == ["3.0 MB/s", "1.0 KB/s", "12"])
        #expect(stats.map(\.note) == ["累计 5.0 GB", "累计 3.0 MB", "当前活跃的连接"])
    }

    @Test("速率还没算出来：两格写破折号，连接数照常显示")
    func statsWithoutARate() {
        let stats = onlineState().stats(rate: nil)
        #expect(stats.map(\.value) == ["—", "—", "3"])
    }

    @Test("流量读不到：一格也没有")
    func statsWithoutTraffic() {
        #expect(onlineState(traffic: nil).stats(rate: nil).isEmpty)
    }

    // MARK: 订阅

    @Test("没有订阅源：订阅那一块不出现")
    func noSubscriptionBlock() {
        let state = onlineState(subscription: noSubscription)
        #expect(state.subscriptionLine.isEmpty)
        #expect(!state.hasSubscriptionBlock)
        #expect(!state.subscriptionMissing)
    }

    @Test("有订阅源：那一块出现，一句话写明节点数")
    func subscriptionBlock() {
        let state = onlineState(subscription: sampleSubscription())
        #expect(state.hasSubscriptionBlock)
        #expect(state.subscriptionLine.hasPrefix("订阅 12 个节点 · 更新于 "))
    }

    @Test("填了地址、内核里却没有订阅源：那一块出现并说明怎么办")
    func subscriptionNotWiredIn() {
        let state = onlineState(subscription: sampleSubscription(configured: true, provider: false, nodes: 0))
        #expect(state.subscriptionMissing)
        #expect(state.hasSubscriptionBlock)
        #expect(state.subscriptionLine.isEmpty)
    }

    @Test("失败原因或设置警告也让那一块出现")
    func subscriptionWithSomethingToSay() {
        let failed = onlineState(subscription: sampleSubscription(configured: false, provider: false, error: "不通"))
        #expect(failed.hasSubscriptionBlock)
        let warned = onlineState(subscription: sampleSubscription(configured: false, provider: false, warning: "间隔不对"))
        #expect(warned.hasSubscriptionBlock)
    }

    @Test("订阅那一行按「 · 」切成几段，手机上一段一行地排")
    func subscriptionLineParts() {
        let parts = ClashFormat.subscriptionParts(onlineState(subscription: sampleSubscription()).subscriptionLine)
        #expect(parts.count == 3)
        #expect(parts[0] == "订阅 12 个节点")
        #expect(parts[2] == "每 24 小时自动更新")
        #expect(ClashFormat.subscriptionParts("").isEmpty)
    }
}
