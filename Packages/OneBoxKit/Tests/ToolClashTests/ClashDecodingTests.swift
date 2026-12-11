import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolClash

/// 夹具 JSON 的形状抄自后端的 `stateView`、`subscriptionView` 与几个操作的响应；这里证明每个字段都落到对应的属性上。
struct ClashDecodingTests {
    private struct StateEnvelope: Decodable { let data: ClashState }
    private struct TestEnvelope: Decodable { let data: ClashTestResult }
    private struct RefreshEnvelope: Decodable { let data: ClashSubscriptionResult }

    private func decodeState(_ name: String) throws -> ClashState {
        try Fixture.decode(StateEnvelope.self, from: "clash/\(name)").data
    }

    @Test("默认夹具：在线、规则模式、有流量与订阅，四个代理组")
    func decodeDefault() throws {
        let state = try decodeState("state-default.json")
        #expect(state.online)
        #expect(state.problem.isEmpty)
        #expect(state.message.isEmpty)
        #expect(state.controller == "http://127.0.0.1:9090")
        #expect(state.version == "v1.19.33")
        #expect(state.mode == "rule")
        #expect(state.mixedPort == 7890)
        #expect(state.httpPort == 0)
        #expect(state.socksPort == 0)
        #expect(
            state.traffic
                == ClashTraffic(
                    uploadTotal: 3_407_872, downloadTotal: 5_368_709_120, connections: 12, at: 1_796_722_200_000))
        #expect(state.groups.map(\.name) == ["自动故障转移", "手动/选择 1", "负载均衡", "GLOBAL"])
        let fallback = state.groups[0]
        #expect(fallback.type == "Fallback")
        #expect(fallback.now == "🇭🇰 香港 01")
        #expect(fallback.fixed.isEmpty)
        #expect(fallback.selectable)
        #expect(fallback.nodes.map(\.name) == ["🇭🇰 香港 01", "🇯🇵 日本/东京 02", "🇸🇬 新加坡 03", "🇺🇸 美国 04"])
        #expect(fallback.nodes.map(\.delay) == [87, 0, 312, 845])
        #expect(fallback.nodes[2].type == "Trojan")
        let balance = state.groups[2]
        #expect(!balance.selectable)
        #expect(balance.now.isEmpty)
        #expect(
            state.subscription
                == ClashSubscription(
                    configured: true, provider: true, nodes: 12, pending: false, updatedAt: "2026-12-08T00:30:00Z",
                    intervalHours: 24, error: "", warning: ""))
    }

    @Test("钉住的组：fixed 有值，此刻在用的就是它")
    func decodePinned() throws {
        let fallback = try decodeState("state-pinned.json").groups[0]
        #expect(fallback.fixed == "🇯🇵 日本/东京 02")
        #expect(fallback.now == "🇯🇵 日本/东京 02")
        #expect(fallback.isPinned)
    }

    @Test("全局模式：mode 读成 global，GLOBAL 组在用某个节点")
    func decodeGlobalMode() throws {
        let state = try decodeState("state-global-mode.json")
        #expect(state.mode == "global")
        #expect(state.groups.last?.now == "🇭🇰 香港 01")
    }

    @Test("读不到流量：traffic 是 null，订阅源没有")
    func decodeNoTraffic() throws {
        let state = try decodeState("state-no-traffic.json")
        #expect(state.traffic == nil)
        #expect(!state.subscription.configured)
        #expect(!state.subscription.provider)
    }

    @Test("连不上 Clash：online 为假，带原因与服务器写好的说明，没有分组")
    func decodeOffline() throws {
        let state = try decodeState("state-offline.json")
        #expect(!state.online)
        #expect(state.problem == "unreachable")
        #expect(state.message.hasPrefix("连不上 Clash 的控制接口"))
        #expect(state.groups.isEmpty)
        #expect(state.traffic == nil)
        #expect(state.mode.isEmpty)
    }

    @Test("订阅拉取失败：error 与 warning 都带上")
    func decodeRefreshFailed() throws {
        let subscription = try decodeState("state-refresh-failed.json").subscription
        #expect(subscription.error == "订阅服务器说没有权限（HTTP 403）：多半是链接过期了。")
        #expect(subscription.warning == "「订阅更新间隔」不是 1 到 168 之间的整数，已按 24 小时处理。")
    }

    @Test("测速与更新订阅的响应")
    func decodeActionResults() throws {
        #expect(
            try Fixture.decode(TestEnvelope.self, from: "clash/test.json").data == ClashTestResult(total: 4, alive: 3))
        #expect(
            try Fixture.decode(RefreshEnvelope.self, from: "clash/refresh.json").data
                == ClashSubscriptionResult(nodes: 15, updatedAt: "2026-12-08T09:30:00Z"))
    }

    @Test("模式的原始值就是后端认的字符串，也只有这三种")
    func modesMatchTheBackend() {
        #expect(ClashMode.allCases.map(\.rawValue) == ["rule", "global", "direct"])
    }
}
