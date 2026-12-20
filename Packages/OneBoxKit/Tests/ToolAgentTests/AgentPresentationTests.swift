import Foundation
import OneBoxCore
import Testing

@testable import ToolAgent

struct AgentPresentationTests {
    private let beijing = TimeZone(identifier: "Asia/Shanghai")!

    // MARK: 会话的名字与第二行

    @Test("会话没有名字时叫「未命名会话」，有名字就用它自己的")
    func titles() {
        #expect(AgentPresentation.title(of: makeThread(title: "")) == "未命名会话")
        #expect(AgentPresentation.title(of: makeThread(title: "排查磁盘占用")) == "排查磁盘占用")
    }

    @Test("第二行：运行中写「运行中」，否则是最后动过的时间（读者所在时区，精确到分）")
    func metaLine() {
        let idle = makeThread(updatedAt: "2026-12-09T03:30:00Z")
        #expect(AgentPresentation.meta(of: idle, timeZone: beijing) == "2026-12-09 11:30")
        let running = makeThread(running: true)
        #expect(AgentPresentation.meta(of: running, timeZone: beijing) == "运行中")
    }

    @Test("时间读不懂时原样写出来，不写 NaN")
    func metaKeepsAnUnreadableTime() {
        let thread = makeThread(updatedAt: "昨天")
        #expect(AgentPresentation.meta(of: thread, timeZone: beijing) == "昨天")
    }

    // MARK: 横幅

    @Test("还没读到状态、连着：没有横幅；一次没读到不该吓人")
    func noBannerWhileConnectedOrUnknown() {
        #expect(AgentPresentation.banner(for: nil) == nil)
        #expect(AgentPresentation.banner(for: makeStatus()) == nil)
    }

    @Test("装了但没连上：说去看服务的状态；根本没装：说怎么装")
    func bannerPicksTheTextByInstalled() throws {
        let down = try #require(AgentPresentation.banner(for: makeStatus(connected: false, installed: true)))
        #expect(down.heading == "没连上 Codex 服务")
        #expect(down.text.contains("systemctl status onebox-codex"))
        #expect(down.text.hasSuffix("点「重新检查」。"))
        let missing = try #require(AgentPresentation.banner(for: makeStatus(connected: false, installed: false)))
        #expect(missing.heading == "服务器上还没装 Codex 服务")
        #expect(missing.text.contains("deploy/agent/install.sh"))
        #expect(missing.text.contains("docs/agent.md"))
    }

    // MARK: 用量摘要

    @Test("写新会话时还没有本会话的数字；会话里还没有用量写「暂无用量记录」")
    func emptyFigures() {
        #expect(AgentPresentation.summary(usage: nil).figures.isEmpty)
        #expect(
            AgentPresentation.summary(usage: AgentUsageTotals.none).figures
                == [.init(id: "none", text: "本会话 暂无用量记录", isWarning: false)])
    }

    @Test("有用量：Token 与缓存命中两段，没有金额")
    func figures() {
        let usage = AgentUsageTotals(input: 18234, cached: 12000, output: 1520)
        let summary = AgentPresentation.summary(usage: usage)
        #expect(
            summary.figures == [
                .init(id: "tokens", text: "本会话 1.98 万 Token", isWarning: false),
                .init(id: "hit", text: "缓存命中 65.8%", isWarning: false),
            ])
    }

    // MARK: 每一轮末尾的用量

    @Test("一轮的用量那一行：本轮 Token、输入与命中率、输出")
    func turnUsageLine() {
        let line = AgentPresentation.turnUsage(makeTotals(8972, 8704, 2))
        #expect(line == ["本轮 8,974 Token", "输入 8,972（命中 97.0%）", "输出 2"])
    }

    @Test("数大了写成万：2.06 万 Token、输入 2 万")
    func turnUsageLineInTenThousands() {
        let line = AgentPresentation.turnUsage(makeTotals(20_000, 18_000, 600))
        #expect(line == ["本轮 2.06 万 Token", "输入 2 万（命中 90.0%）", "输出 600"])
    }

    @Test("没有数字可摆（还没有、全是零、记账之前的回合）就没有这一行")
    func noTurnUsageLine() {
        #expect(AgentPresentation.turnUsage(nil) == nil)
        #expect(AgentPresentation.turnUsage(makeTotals(0, 0, 0)) == nil)
    }
}
