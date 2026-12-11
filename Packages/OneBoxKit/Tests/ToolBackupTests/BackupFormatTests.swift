import Foundation
import Testing

@testable import ToolBackup

/// 逐条对应 Web 的 `format.test.ts` 与 `status.test.ts`：同一份数据，两个客户端写出同一句话。
struct BackupFormatTests {
    @Test("摘要说清楚传了什么、去了哪、花了多久")
    func summaryOfAGoodRun() {
        #expect(
            BackupFormat.summarizeRun(sampleRun("r1")) == "数据库 1.2 MB · 上传 3 个文件（4.5 MB） · 120 个没变化，已跳过 · 用时 12 秒")
    }

    @Test("没发生的事不写")
    func summaryLeavesOutWhatDidNotHappen() {
        let quiet = RunRecord(
            id: "r1", trigger: "schedule", status: "ok", startedAt: "2026-12-01T08:00:00Z",
            finishedAt: "2026-12-01T08:00:12Z", dbName: "x", dbBytes: 1_258_291, filesUploaded: 0, filesSkipped: 5,
            filesFailed: 0, filesBytes: 0, pruned: 0, error: nil)
        #expect(BackupFormat.summarizeRun(quiet) == "数据库 1.2 MB · 上传 0 个文件 · 5 个没变化，已跳过 · 用时 12 秒")
    }

    @Test("一个文件都没有就说没有文件，不写「上传 0 个」")
    func summaryWithNoFiles() {
        let empty = RunRecord(
            id: "r1", trigger: "schedule", status: "ok", startedAt: "2026-12-01T08:00:00Z",
            finishedAt: "2026-12-01T08:00:12Z", dbName: "x", dbBytes: 1_258_291, filesUploaded: 0, filesSkipped: 0,
            filesFailed: 0, filesBytes: 0, pruned: 0, error: nil)
        let text = BackupFormat.summarizeRun(empty)
        #expect(text.contains("没有文件"))
        #expect(!text.contains("上传"))
    }

    @Test("失败的文件与清理掉的旧备份都要报")
    func summaryReportsFailuresAndPruning() {
        let rough = RunRecord(
            id: "r1", trigger: "schedule", status: "partial", startedAt: "2026-12-01T08:00:00Z",
            finishedAt: "2026-12-01T08:00:12Z", dbName: "x", dbBytes: 1_258_291, filesUploaded: 3, filesSkipped: 120,
            filesFailed: 2, filesBytes: 4_718_592, pruned: 1, error: nil)
        let text = BackupFormat.summarizeRun(rough)
        #expect(text.contains("2 个失败"))
        #expect(text.contains("清理了 1 份旧数据库备份"))
    }

    @Test("数据库没传上去要明说")
    func summaryWhenTheDatabaseNeverMadeIt() {
        let failed = RunRecord(
            id: "r1", trigger: "schedule", status: "failed", startedAt: "2026-12-01T08:00:00Z",
            finishedAt: "2026-12-01T08:00:12Z", dbName: nil, dbBytes: nil, filesUploaded: 0, filesSkipped: 0,
            filesFailed: 0, filesBytes: 0, pruned: 0, error: nil)
        #expect(BackupFormat.summarizeRun(failed).contains("数据库没有备份"))
    }

    @Test("空的数据库名也算没有备份")
    func summaryWithAnEmptyDatabaseName() {
        let blank = RunRecord(
            id: "r1", trigger: "schedule", status: "failed", startedAt: "2026-12-01T08:00:00Z", finishedAt: nil,
            dbName: "", dbBytes: nil, filesUploaded: 0, filesSkipped: 0, filesFailed: 0, filesBytes: 0, pruned: 0,
            error: nil)
        #expect(BackupFormat.summarizeRun(blank).contains("数据库没有备份"))
    }

    @Test("上传了文件却没有字节数时不写括号")
    func summaryWithoutFileBytes() {
        let noBytes = RunRecord(
            id: "r1", trigger: "schedule", status: "ok", startedAt: "2026-12-01T08:00:00Z", finishedAt: nil,
            dbName: "x", dbBytes: 1024, filesUploaded: 2, filesSkipped: 0, filesFailed: 0, filesBytes: 0, pruned: 0,
            error: nil)
        #expect(BackupFormat.summarizeRun(noBytes) == "数据库 1 KB · 上传 2 个文件")
    }

    @Test(
        "结束时间没法用时不写用时",
        arguments: [nil, "2026-12-01T07:59:00Z", "not a time"] as [String?])
    func summaryHasNoDurationWithoutAUsableEnd(finishedAt: String?) {
        let odd = RunRecord(
            id: "r1", trigger: "schedule", status: "ok", startedAt: "2026-12-01T08:00:00Z", finishedAt: finishedAt,
            dbName: "x", dbBytes: 1024, filesUploaded: 0, filesSkipped: 0, filesFailed: 0, filesBytes: 0, pruned: 0,
            error: nil)
        #expect(!BackupFormat.summarizeRun(odd).contains("用时"))
    }

    // MARK: 授权网址

    @Test("https 地址原样放行")
    func httpsPassesThrough() {
        #expect(
            BackupFormat.safeHTTPSURL("https://www.google.com/device")?.absoluteString
                == "https://www.google.com/device")
    }

    @Test(
        "不是 https 的地址一律拒绝",
        arguments: [
            "javascript:alert(1)", "http://www.google.com/device", "data:text/html,hi", "//www.google.com/device",
            "google.com/device", "", "https://",
        ])
    func nonHTTPSIsRefused(raw: String) {
        #expect(BackupFormat.safeHTTPSURL(raw) == nil)
    }

    @Test("没有地址就是没有链接")
    func missingAddress() {
        #expect(BackupFormat.safeHTTPSURL(nil) == nil)
    }

    @Test("协议名大小写不敏感")
    func schemeCaseIsIgnored() {
        #expect(BackupFormat.safeHTTPSURL("HTTPS://www.google.com/device") != nil)
    }

    // MARK: 结果的字与语气

    @Test(
        "三种已知的结果各有自己的字和语气",
        arguments: [
            ("ok", "成功", RunLook.Tone.success), ("partial", "部分成功", .warning), ("failed", "失败", .danger),
        ])
    func knownStatuses(status: String, label: String, tone: RunLook.Tone) {
        #expect(BackupFormat.describeRun(status) == RunLook(label: label, tone: tone))
    }

    @Test("不分大小写、不理两边的空白")
    func statusIgnoresCaseAndSpaces() {
        #expect(BackupFormat.describeRun("  OK ").label == "成功")
    }

    @Test("不认识的状态原样保留，别让一个新状态把整行弄空")
    func unknownStatusIsKept() {
        #expect(BackupFormat.describeRun("Throttled") == RunLook(label: "throttled", tone: .muted))
    }

    @Test("太长的未知状态截断到放得进一行")
    func longUnknownStatusIsCut() {
        #expect(BackupFormat.describeRun(String(repeating: "x", count: 100)).label.count == 24)
    }

    @Test("空状态写「未知」")
    func emptyStatus() {
        #expect(BackupFormat.describeRun("") == RunLook(label: "未知", tone: .muted))
    }
}
