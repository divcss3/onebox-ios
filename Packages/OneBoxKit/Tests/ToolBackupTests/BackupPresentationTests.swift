import Foundation
import Testing

@testable import ToolBackup

/// 状态卡上的标题、第二行与按钮条件，对应 Web 的 `StatusCard.vue`。
struct BackupPresentationTests {
    private let utc = TimeZone(identifier: "UTC")!

    // MARK: 标题

    @Test("备份在跑时说正在备份，压过一切别的状态")
    func runningWinsOverEverything() {
        let status = sampleStatus(
            setup: sampleSetup(authorized: false, authInvalid: true), ready: false, running: true,
            history: [sampleRun("r1", status: "failed")])
        #expect(status.headline == BackupHeadline(text: "正在备份…", tone: .success))
    }

    @Test("授权失效比「没配完」说得更具体")
    func authInvalidBeatsNotReady() {
        let status = sampleStatus(setup: sampleSetup(authorized: false, authInvalid: true), ready: false)
        #expect(status.headline == BackupHeadline(text: "Google 授权已失效", tone: .danger))
    }

    @Test("没配齐时说还没配完")
    func notReady() {
        let status = unconnectedStatus()
        #expect(status.headline == BackupHeadline(text: "还没配置完", tone: .muted))
    }

    @Test(
        "配齐之后看上一次的结果",
        arguments: [
            ("failed", "上次备份失败", RunLook.Tone.danger), ("partial", "上次备份部分成功", .warning),
            ("ok", "运行正常", .success), ("Throttled", "已就绪", .success),
        ])
    func headlineFollowsTheLastRun(lastStatus: String, text: String, tone: RunLook.Tone) {
        let status = sampleStatus(history: [sampleRun("r2", status: lastStatus), sampleRun("r1")])
        #expect(status.headline == BackupHeadline(text: text, tone: tone))
    }

    @Test("还没备份过就是已就绪")
    func readyWithoutHistory() {
        #expect(sampleStatus(history: []).headline == BackupHeadline(text: "已就绪", tone: .success))
    }

    // MARK: 第二行

    @Test("第二行写节奏、保留份数与下次备份的时间")
    func detailLine() {
        let status = sampleStatus()
        #expect(status.detail(timeZone: utc) == "每 12 小时备份一次 · 数据库保留最近 28 份 · 下次备份 2026-12-01 20:00")
    }

    @Test("正在备份时不许诺下一次")
    func noNextRunWhileRunning() {
        var status = sampleStatus()
        status.running = true
        #expect(status.detail(timeZone: utc) == "每 12 小时备份一次 · 数据库保留最近 28 份")
    }

    @Test("没有排下次时不写下次备份")
    func noNextRunWhenNotScheduled() {
        var status = sampleStatus()
        status.nextRunAt = nil
        #expect(!status.detail(timeZone: utc).contains("下次备份"))
    }

    // MARK: 最近一次成功与按钮

    @Test("上次成功备份取历史里最新的那条成功的")
    func lastGoodSkipsFailures() {
        let status = sampleStatus(history: [
            sampleRun("r3", status: "failed"), sampleRun("r2", status: "partial"), sampleRun("r1"),
        ])
        #expect(status.lastGood?.id == "r1")
    }

    @Test("一次成功的都没有就没有「上次成功备份」")
    func noLastGood() {
        #expect(sampleStatus(history: [sampleRun("r1", status: "failed")]).lastGood == nil)
    }

    @Test(
        "连着或令牌失效时才有「断开连接」，从没连过的没有",
        arguments: [
            (true, false, true), (false, true, true), (false, false, false),
        ])
    func canDisconnect(authorized: Bool, authInvalid: Bool, expected: Bool) {
        let status = sampleStatus(setup: sampleSetup(authorized: authorized, authInvalid: authInvalid))
        #expect(status.canDisconnect == expected)
    }

    @Test("在跑或在等授权时刷得勤")
    func fastPolling() {
        #expect(sampleStatus(running: true).needsFastPolling)
        #expect(unconnectedStatus(authorization: pendingAuthorization()).needsFastPolling)
        #expect(!sampleStatus().needsFastPolling)
        let failed = DeviceAuthorization(
            state: "failed", userCode: nil, verificationURL: nil, expiresAt: nil, error: "Google 拒绝了")
        #expect(!unconnectedStatus(authorization: failed).needsFastPolling)
    }

    @Test("授权失败的原因只在失败态里有")
    func failureMessage() {
        let failed = DeviceAuthorization(
            state: "failed", userCode: nil, verificationURL: nil, expiresAt: nil, error: "Google 拒绝了")
        #expect(failed.failureMessage == "Google 拒绝了")
        #expect(pendingAuthorization().failureMessage == nil)
    }
}
