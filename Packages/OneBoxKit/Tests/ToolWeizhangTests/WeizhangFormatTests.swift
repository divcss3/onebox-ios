import Foundation
import OneBoxCore
import Testing

@testable import ToolWeizhang

/// 与 Web 的 `format.test.ts` 逐条对应：同样的输入，同样的说法。
struct WeizhangFormatTests {
    // MARK: 状态怎么说

    @Test("本地举报的四个状态与上游的三个状态码各有各的说法与色调")
    func statusLooks() {
        let expected: [(String, String, WeizhangTone)] = [
            ("scheduled", "待提交", .muted), ("submitting", "提交中", .warning), ("failed", "提交失败", .danger),
            ("submitted", "已提交", .success), ("0", "受理中", .warning), ("3", "审核通过", .success),
            ("4", "审核未通过", .danger),
        ]
        for (status, label, tone) in expected {
            let look = WeizhangFormat.describeStatus(status)
            #expect(look.label == label, "\(status) 应当说成「\(label)」")
            #expect(look.tone == tone, "\(status) 的色调")
        }
    }

    @Test("不认识的状态原样显示，色调是中性的：不至于空白，也不吓人")
    func unknownStatus() {
        let look = WeizhangFormat.describeStatus("5")
        #expect(look == WeizhangStatusLook(label: "5", tone: .muted))
    }

    // MARK: 后台下一次会提交的时刻

    @Test("没有重试时刻：就是约定的提交时刻")
    func attemptWithoutRetry() {
        #expect(
            WeizhangFormat.nextAttemptAt(submitAt: "2026-12-09T02:00:00Z", nextTryAt: nil) == "2026-12-09T02:00:00Z")
        #expect(
            WeizhangFormat.nextAttemptAt(submitAt: "2026-12-09T02:00:00Z", nextTryAt: "") == "2026-12-09T02:00:00Z")
    }

    @Test("重试时刻比约定的晚：失败后排队等重试，显示重试的时刻")
    func attemptPrefersLaterRetry() {
        #expect(
            WeizhangFormat.nextAttemptAt(submitAt: "2026-12-08T02:00:00Z", nextTryAt: "2026-12-09T03:00:00Z")
                == "2026-12-09T03:00:00Z")
    }

    @Test("重试时刻比约定的早：服务器要等两个时刻都过了才处理，显示约定的那个")
    func attemptKeepsLaterSubmit() {
        #expect(
            WeizhangFormat.nextAttemptAt(submitAt: "2026-12-09T02:00:00Z", nextTryAt: "2026-12-08T03:00:00Z")
                == "2026-12-09T02:00:00Z")
    }

    @Test("时刻读不懂时不乱猜：回约定的提交时刻")
    func attemptWithUnparsableTimes() {
        #expect(
            WeizhangFormat.nextAttemptAt(submitAt: "2026-12-09T02:00:00Z", nextTryAt: "不是时间") == "2026-12-09T02:00:00Z")
    }

    // MARK: 从列表里消失，是不是提交成功了

    private let now = DateParsing.iso8601("2026-12-09T02:00:00Z")!

    @Test("看见它正在提交：消失就是提交成功了")
    func submittingThenGone() {
        #expect(WeizhangFormat.looksSubmitted(sampleReport(status: .submitting), now: now))
    }

    @Test("约定的提交时刻已到：两次查看之间服务器就提交完了")
    func dueThenGone() {
        let due = sampleReport(submitAt: "2026-12-09T01:59:00Z")
        #expect(WeizhangFormat.looksSubmitted(due, now: now))
    }

    @Test("时刻还早的：不会自己消失，那是在别处被删了")
    func futureThenGone() {
        let later = sampleReport(submitAt: "2026-12-09T05:00:00Z")
        #expect(!WeizhangFormat.looksSubmitted(later, now: now))
    }

    @Test("本机时钟可能慢一分钟：差在一分钟以内也当作到点了，再远一点就不是")
    func clockSkewBoundary() {
        let justInside = sampleReport(submitAt: "2026-12-09T02:01:00Z")
        let justOutside = sampleReport(submitAt: "2026-12-09T02:01:01Z")
        #expect(WeizhangFormat.looksSubmitted(justInside, now: now))
        #expect(!WeizhangFormat.looksSubmitted(justOutside, now: now))
    }

    @Test("已失败的不会自己消失：就算时刻早已过了")
    func failedThenGone() {
        let failed = sampleReport(status: .failed, submitAt: "2026-12-08T01:00:00Z", attempts: 5)
        #expect(!WeizhangFormat.looksSubmitted(failed, now: now))
    }

    @Test("在等重试的举报：看重试的时刻而不是早已过去的约定时刻")
    func retryingUsesRetryTime() {
        let waiting = sampleReport(
            submitAt: "2026-12-08T02:00:00Z", nextTryAt: "2026-12-09T05:00:00Z", attempts: 1)
        #expect(!WeizhangFormat.looksSubmitted(waiting, now: now))
    }

    // MARK: 资料

    @Test("查举报记录要 token 与两项查询凭据：缺一项都不行，只有空白也算没填")
    func canQueryRecords() {
        let complete = sampleFields(filled: fullProfile.merging(["query_id_card": "x", "query_token": "y"]) { $1 })
        #expect(WeizhangFormat.canQueryRecords(complete))

        let withoutQueryToken = sampleFields(filled: fullProfile.merging(["query_id_card": "x"]) { $1 })
        #expect(!WeizhangFormat.canQueryRecords(withoutQueryToken))

        let blank = sampleFields(filled: fullProfile.merging(["query_id_card": "x", "query_token": "   "]) { $1 })
        #expect(!WeizhangFormat.canQueryRecords(blank))

        let withoutToken = sampleFields(filled: ["query_id_card": "x", "query_token": "y"])
        #expect(!WeizhangFormat.canQueryRecords(withoutToken))
        #expect(!WeizhangFormat.canQueryRecords([]))
    }

    @Test("还缺几项只数必填的：选填的不计入，只有空白算没填")
    func missingCount() {
        #expect(WeizhangFormat.missingCount(sampleFields()) == 7)
        #expect(WeizhangFormat.missingCount(sampleFields(filled: fullProfile)) == 0)
        #expect(WeizhangFormat.missingCount(sampleFields(filled: fullProfile.merging(["name": "  "]) { $1 })) == 1)
    }

    @Test("度数照画面上印的写法：不补零")
    func degreesWithoutPaddingZeros() {
        #expect(WeizhangFormat.degrees(22.6935) == "22.6935")
        #expect(WeizhangFormat.degrees(114) == "114")
        #expect(WeizhangFormat.degrees(-0.5) == "-0.5")
        #expect(WeizhangFormat.degrees(0) == "0")
    }

    @Test("度数最多六位小数，浮点数的尾巴丢掉")
    func degreesKeepAtMostSixDecimals() {
        #expect(WeizhangFormat.degrees(22.693500000000004) == "22.6935")
        #expect(WeizhangFormat.degrees(113.9246123456) == "113.924612")
    }

    @Test("略小于 0 的数四舍五入成 0，不会写成 -0")
    func degreesDoNotWriteANegativeZero() {
        #expect(WeizhangFormat.degrees(-0.0000001) == "0")
        #expect(WeizhangFormat.degrees(-0.0000005) == "0")
    }

    // MARK: 视频里的时刻

    @Test("视频里的时刻写到十分之一秒，一小时以上带小时")
    func videoTimes() {
        let expected: [(Double, String)] = [
            (0, "0:00.0"), (0.5, "0:00.5"), (5.04, "0:05.0"), (12.3, "0:12.3"), (65.5, "1:05.5"), (600, "10:00.0"),
            (3725.5, "1:02:05.5"),
        ]
        for (seconds, text) in expected {
            #expect(WeizhangFormat.videoTime(seconds) == text, "\(seconds) 秒应当写成 \(text)")
        }
    }

    @Test("向下取整：不会显示出比视频此刻更晚的时间")
    func videoTimeRoundsDown() {
        #expect(WeizhangFormat.videoTime(59.99) == "0:59.9")
    }

    @Test("不是时间的数也有个说得过去的写法")
    func videoTimeOfNonTimes() {
        #expect(WeizhangFormat.videoTime(.nan) == "0:00.0")
        #expect(WeizhangFormat.videoTime(-3) == "0:00.0")
        #expect(WeizhangFormat.videoTime(.infinity) == "0:00.0")
    }

    @Test("一段时间的长度取到十分之一秒，多余的 .0 不写")
    func spans() {
        #expect(WeizhangFormat.span(11.5) == "11.5 秒")
        #expect(WeizhangFormat.span(12) == "12 秒")
        #expect(WeizhangFormat.span(0.04) == "0 秒")
        #expect(WeizhangFormat.span(.nan) == "0 秒")
        #expect(WeizhangFormat.span(0.05) == "0.1 秒")
    }

    // MARK: 违法时间

    @Test("行车记录仪格式的时刻合法，前后的空白不算")
    func acceptsADashcamTime() {
        #expect(WeizhangFormat.isIllegalTime("2026-11-20 10:00:00"))
        #expect(WeizhangFormat.isIllegalTime(" 2026-11-20 23:59:59 "))
        #expect(WeizhangFormat.isIllegalTime("2028-02-29 00:00:00"))
    }

    @Test("格式不对或根本不存在的时刻都不合法")
    func rejectsImpossibleTimes() {
        let bad = [
            "", "2026-11-20", "2026/11/20 10:00:00", "2026-11-20T10:00:00", "2026-11-20 10:00", "2026-13-01 10:00:00",
            "2026-02-30 10:00:00", "2026-11-20 24:00:00", "2026-11-20 10:61:00", "2026-11-20 10:00:61",
            "2027-02-29 10:00:00", "2026-00-10 10:00:00", "2026-11-00 10:00:00", "２０２６-11-20 10:00:00",
            "2026-11-20  10:00:00", "2026-11-20 10:00:00x",
        ]
        for text in bad {
            #expect(!WeizhangFormat.isIllegalTime(text), "\(text) 不该合法")
        }
    }

    @Test("坐标写六位小数")
    func coordinatesWithSixDecimals() {
        #expect(WeizhangFormat.coordinates(lat: 22.5431, lng: 114.0579) == "22.543100, 114.057900")
        #expect(WeizhangFormat.coordinates(lat: 0, lng: 0) == "")
    }
}
