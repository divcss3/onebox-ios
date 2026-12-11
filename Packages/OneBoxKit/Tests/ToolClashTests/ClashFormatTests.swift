import Foundation
import OneBoxCore
import Testing

@testable import ToolClash

/// 格式化与文字的口径，逐条对应 Web 的 `format.test.ts`；两个客户端对同一个数该写出同一串字。
struct ClashFormatTests {
    // MARK: 大小与速率

    private static let sizeCases: [(Double, String)] = [
        (0, "0 B"), (999, "999 B"), (1024, "1.0 KB"), (1536, "1.5 KB"), (1024 * 1024, "1.0 MB"),
        (5 * Double(1 << 30), "5.0 GB"), (3.5 * Double(1 << 40), "3.5 TB"),
        // TB 是最大的单位，再大就写成几千 TB，不会冒出不存在的单位（与 Core 的 `Format.size` 不同，它会写到 PB）。
        (Double(1 << 50), "1024.0 TB"),
        // 1023.99 KB 取一位小数会写成 1024.0 KB，应当进位。
        (1024 * 1024 - 1, "1.0 MB"),
    ]

    @Test("大小写成二进制单位、一位小数", arguments: ClashFormatTests.sizeCases)
    func sizeUnits(bytes: Double, expected: String) {
        #expect(ClashFormat.size(bytes) == expected)
    }

    @Test("不是整数的速率按四舍五入写成整数字节")
    func fractionalRateIsWholeBytes() {
        #expect(ClashFormat.size(12.6) == "13 B")
    }

    @Test("不到 1 KB 的数四舍五入后凑满 1024 时，进位成 1.0 KB")
    func almostOneKilobyteCarries() {
        #expect(ClashFormat.size(1023.6) == "1.0 KB")
    }

    @Test("不是大小的数写破折号")
    func notASizeIsADash() {
        #expect(ClashFormat.size(-1) == "—")
        #expect(ClashFormat.size(.nan) == "—")
        #expect(ClashFormat.size(.infinity) == "—")
    }

    @Test("速率是每秒的大小；还没有速率时是破折号")
    func rateIsSizePerSecondOrADash() {
        #expect(ClashFormat.rate(1536) == "1.5 KB/s")
        #expect(ClashFormat.rate(0) == "0 B/s")
        #expect(ClashFormat.rate(nil) == "—")
        #expect(ClashFormat.rate(.nan) == "—")
    }

    // MARK: 测速

    @Test(
        "测速结果的文字：-1 没测过，0 测了但失败",
        arguments: [(-1, "未测速"), (0, "超时"), (87, "87 ms"), (1530, "1530 ms")])
    func delayText(delay: Int, expected: String) {
        #expect(ClashFormat.delay(delay) == expected)
    }

    @Test(
        "延迟的颜色看结果好坏：没测过是次要色（那不是故障），失败和很慢是危险色，文字本身也写明了结果",
        arguments: [
            (-1, ClashTone.muted), (0, .danger), (120, .success), (300, .success), (301, .warning), (800, .warning),
            (801, .danger),
        ])
    func delayTone(delay: Int, expected: ClashTone) {
        #expect(ClashFormat.delayTone(delay) == expected)
    }

    // MARK: 代理组与问题

    @Test(
        "代理组类型的中文名，内核各版本类型名的大小写不一样",
        arguments: [
            ("Selector", "手动选择"), ("Fallback", "故障转移"), ("URLTest", "自动测速"), ("LoadBalance", "负载均衡"),
            ("Relay", "链式代理"), ("selector", "手动选择"), ("URLTEST", "自动测速"),
        ])
    func kindNames(type: String, expected: String) {
        #expect(ClashFormat.groupKind(type) == expected)
    }

    @Test("不认识的类型原样写内核的说法，内核没给就写「代理组」")
    func unknownKinds() {
        #expect(ClashFormat.groupKind("Smart") == "Smart")
        #expect(ClashFormat.groupKind("") == "代理组")
    }

    @Test(
        "连不上或用不了时的标题；服务器日后加了新的原因，页面也要有话可说",
        arguments: [
            ("unreachable", "连不上 Clash"), ("unauthorized", "控制接口的密钥不对"), ("invalid_url", "控制接口的地址不对"),
            ("failed", "Clash 返回了意外的结果"), ("", "Clash 现在用不了"), ("brand_new", "Clash 现在用不了"),
        ])
    func problemTitles(problem: String, expected: String) {
        #expect(ClashFormat.problemTitle(problem) == expected)
    }

    @Test("端口只写内核真在听的，没开的（0）不写")
    func portsOnlyThoseListenedOn() {
        #expect(ClashFormat.portText(mixed: 7890, http: 0, socks: 0) == "混合端口 7890")
        #expect(ClashFormat.portText(mixed: 0, http: 8080, socks: 1080) == "HTTP 端口 8080 · SOCKS 端口 1080")
        #expect(ClashFormat.portText(mixed: 7890, http: 8080, socks: 0) == "混合端口 7890 · HTTP 端口 8080")
        #expect(ClashFormat.portText(mixed: 0, http: 0, socks: 0) == "")
    }

    // MARK: 模式

    @Test("只开放服务器认的三种模式，顺序是人想到它们的顺序，每种都有说明")
    func modesAreTheThreeTheServerAccepts() {
        #expect(ClashMode.allCases.map(\.rawValue) == ["rule", "global", "direct"])
        #expect(ClashMode.allCases.map(\.label) == ["规则", "全局", "直连"])
        for mode in ClashMode.allCases { #expect(mode.note.count > 8, "\(mode.rawValue) 要有说明") }
    }

    // MARK: 订阅

    private func pulled(
        configured: Bool = true, provider: Bool = true, nodes: Int = 12, pending: Bool = false,
        updatedAt: String = "2026-11-22T08:30:00Z", intervalHours: Int = 24
    ) -> ClashSubscription {
        ClashSubscription(
            configured: configured, provider: provider, nodes: nodes, pending: pending, updatedAt: updatedAt,
            intervalHours: intervalHours, error: "", warning: "")
    }

    @Test("订阅那一行字：几个节点、什么时候更新的、多久自动更新一次")
    func subscriptionSaysCountWhenAndHowOften() {
        let line = ClashFormat.describeSubscription(pulled())
        #expect(line == "订阅 12 个节点 · 更新于 \(Format.dateTime("2026-11-22T08:30:00Z")) · 每 24 小时自动更新")
    }

    @Test("内核里没有订阅源时什么都不说")
    func subscriptionSilentWithoutAProvider() {
        #expect(ClashFormat.describeSubscription(pulled(provider: false)) == "")
    }

    @Test("填了地址、订阅里只有占位节点：说马上会自动拉取，也可以手动更新")
    func subscriptionPendingWithAnAddress() {
        let line = ClashFormat.describeSubscription(pulled(nodes: 1, pending: true, updatedAt: ""))
        #expect(line == "订阅里还没有节点：马上会自动拉取，也可以点「更新订阅」。")
    }

    @Test("没填地址、订阅里只有占位节点：指向系统管理")
    func subscriptionPendingWithoutAnAddress() {
        let line = ClashFormat.describeSubscription(pulled(configured: false, nodes: 1, pending: true, updatedAt: ""))
        #expect(line == "订阅里还没有节点：到「系统管理」填订阅地址后会自动拉取。")
    }

    @Test("没有地址时说明节点不会自动更新")
    func subscriptionWithoutAnAddressNeverUpdates() {
        let line = ClashFormat.describeSubscription(pulled(configured: false, nodes: 2, updatedAt: ""))
        #expect(line == "订阅 2 个节点 · 没有填订阅地址，不会自动更新")
    }

    @Test("有节点却没有拉取记录：说还没有拉取过")
    func subscriptionNeverPulled() {
        let line = ClashFormat.describeSubscription(pulled(nodes: 2, updatedAt: ""))
        #expect(line == "订阅 2 个节点 · 还没有从订阅地址拉取过，马上会自动拉取")
    }

    @Test("自动更新的间隔跟着设置走")
    func subscriptionFollowsTheInterval() {
        #expect(ClashFormat.describeSubscription(pulled(intervalHours: 6)).contains("每 6 小时自动更新"))
    }

    @Test("多段的说明按「 · 」切开，单独一句话不切")
    func subscriptionPartsSplitOnTheSeparator() {
        #expect(ClashFormat.subscriptionParts("订阅 2 个节点 · 没有填订阅地址，不会自动更新") == ["订阅 2 个节点", "没有填订阅地址，不会自动更新"])
        #expect(ClashFormat.subscriptionParts("订阅里还没有节点：马上会自动拉取。") == ["订阅里还没有节点：马上会自动拉取。"])
        #expect(ClashFormat.subscriptionParts("") == [])
    }
}
