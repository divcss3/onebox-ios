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

    @Test("OpenRouter 的会话在第二行前面标出服务商，DeepSeek 的不标")
    func metaNamesOpenRouterOnly() {
        let thread = makeThread(provider: .openrouter, updatedAt: "2026-12-09T03:30:00Z")
        #expect(AgentPresentation.meta(of: thread, timeZone: beijing) == "OpenRouter · 2026-12-09 11:30")
        let running = makeThread(provider: .openrouter, running: true)
        #expect(AgentPresentation.meta(of: running, timeZone: beijing) == "OpenRouter · 运行中")
        let deepSeek = makeThread(provider: .deepseek, running: true)
        #expect(AgentPresentation.meta(of: deepSeek, timeZone: beijing) == "运行中")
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

    @Test("OpenRouter：身份是「OpenRouter · 模型」，没有模型就只写 OpenRouter；不摆 Token，也不摆提醒")
    func openRouterIdentity() {
        let summary = AgentPresentation.summary(
            provider: .openrouter, model: "fixture/model-a:free",
            usage: AgentUsageTotals(input: 5, cached: 0, output: 1, cost: 0),
            balance: makeBalance(), quota: nil, notes: ["给管理员的提醒"])
        #expect(summary.isOpenRouter)
        #expect(summary.identity == "OpenRouter · fixture/model-a:free")
        #expect(summary.figures.isEmpty)
        #expect(summary.balance == nil)
        #expect(summary.notes.isEmpty)
        let bare = AgentPresentation.summary(
            provider: .openrouter, model: "", usage: nil, balance: nil, quota: nil, notes: [])
        #expect(bare.identity == "OpenRouter")
    }

    @Test("OpenRouter 的剩余次数：有数字就摆「今日剩余次数 r / l」；用完加「（已用完）」并标警示")
    func openRouterQuota() throws {
        func quota(_ reading: AgentQuota?) -> AgentUsageSummary.Segment? {
            AgentPresentation.summary(
                provider: .openrouter, model: "m", usage: nil, balance: nil, quota: reading, notes: []
            ).quota
        }
        #expect(quota(makeQuota()) == .init(id: "quota", text: "今日剩余次数 37 / 50", isWarning: false))
        #expect(
            quota(makeQuota(remaining: 0))
                == .init(id: "quota", text: "今日剩余次数 0 / 50（已用完）", isWarning: true))
        #expect(
            quota(makeQuota(state: .failed, remaining: 0, limit: 0, message: "读取 OpenRouter 剩余次数失败"))
                == .init(id: "quota", text: "读取 OpenRouter 剩余次数失败", isWarning: true))
        #expect(quota(makeQuota(state: .none, remaining: 0, limit: 0)) == nil)
        #expect(quota(makeQuota(state: .noKey, remaining: 0, limit: 0, message: "没有设置 Key")) == nil)
        #expect(quota(nil) == nil)
    }

    @Test("DeepSeek：写新会话时还没有本会话的数字，只有余额；会话里还没有用量写「暂无用量记录」")
    func deepSeekFigures() {
        func figures(_ usage: AgentUsageTotals?) -> [AgentUsageSummary.Segment] {
            AgentPresentation.summary(
                provider: .deepseek, model: "", usage: usage, balance: nil, quota: nil, notes: []
            ).figures
        }
        #expect(figures(nil).isEmpty)
        #expect(figures(AgentUsageTotals.none) == [.init(id: "none", text: "本会话 暂无用量记录", isWarning: false)])
    }

    @Test("DeepSeek 有用量：Token、缓存命中、预估金额三段")
    func deepSeekUsage() {
        let usage = AgentUsageTotals(input: 18234, cached: 12000, output: 1520, cost: 0.0123)
        let summary = AgentPresentation.summary(
            provider: .deepseek, model: "", usage: usage, balance: nil, quota: nil, notes: [])
        #expect(
            summary.figures == [
                .init(id: "tokens", text: "本会话 1.98 万 Token", isWarning: false),
                .init(id: "hit", text: "缓存命中 65.8%", isWarning: false),
                .init(id: "cost", text: "预估 ¥0.012", isWarning: false),
            ])
    }

    @Test("DeepSeek 的余额：够用写金额；不可用加「（不足）」并标警示；没配 Key 只是没设置，不标警示；读失败写原因并标警示")
    func deepSeekBalance() {
        func balance(_ reading: AgentBalance?) -> AgentUsageSummary.Segment? {
            AgentPresentation.summary(
                provider: .deepseek, model: "", usage: nil, balance: reading, quota: nil, notes: []
            ).balance
        }
        #expect(balance(makeBalance()) == .init(id: "balance", text: "余额 ¥18.79", isWarning: false))
        #expect(
            balance(makeBalance(available: false, total: "0.00"))
                == .init(id: "balance", text: "余额 ¥0.00（不足）", isWarning: true))
        #expect(
            balance(makeBalance(state: .noKey, available: false, total: "", message: "还没有设置 DeepSeek 的 API Key"))
                == .init(id: "balance", text: "还没有设置 DeepSeek 的 API Key", isWarning: false))
        #expect(
            balance(makeBalance(state: .failed, available: false, total: "", message: "读取 DeepSeek 余额失败"))
                == .init(id: "balance", text: "读取 DeepSeek 余额失败", isWarning: true))
        #expect(balance(nil) == nil)
    }

    @Test("DeepSeek 的摘要带着给管理员的提醒")
    func deepSeekNotes() {
        let summary = AgentPresentation.summary(
            provider: .deepseek, model: "", usage: nil, balance: nil, quota: nil, notes: ["节假日数据还没有取到"])
        #expect(summary.notes == ["节假日数据还没有取到"])
        #expect(!summary.isOpenRouter)
    }

    // MARK: 每一轮末尾的用量

    @Test("一轮的用量那一行：本轮 Token、输入与命中率、输出、金额")
    func turnUsageLine() {
        let line = AgentPresentation.turnUsage(makeTotals(8972, 8704, 2, 0.0004))
        #expect(line == ["本轮 8,974 Token", "输入 8,972（命中 97.0%）", "输出 2", "¥0.0004"])
    }

    @Test("数大了写成万：2.06 万 Token、输入 2 万")
    func turnUsageLineInTenThousands() {
        let line = AgentPresentation.turnUsage(makeTotals(20_000, 18_000, 600, 0.002))
        #expect(line == ["本轮 2.06 万 Token", "输入 2 万（命中 90.0%）", "输出 600", "¥0.0020"])
    }

    @Test("没有数字可摆（还没有、全是零、记账之前的回合）就没有这一行")
    func noTurnUsageLine() {
        #expect(AgentPresentation.turnUsage(nil) == nil)
        #expect(AgentPresentation.turnUsage(makeTotals(0, 0, 0, 0)) == nil)
    }
}
