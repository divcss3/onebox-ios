import Foundation
import OneBoxCore
import Testing

@testable import ToolWeizhang

/// 举报卡片上的进度与失败原因怎么说，逐条对应 Web 的 `ReportRow.vue`。
struct WeizhangPresentationTests {
    private func local(_ iso: String) -> String { Format.dateTime(iso) }

    @Test("待提交：写明几点自动提交")
    func scheduledSchedule() {
        let report = sampleReport(submitAt: "2026-12-09T02:00:00Z")
        #expect(
            WeizhangPresentation.schedule(for: report) == "将在 \(local("2026-12-09T02:00:00Z")) 自动提交")
        #expect(!WeizhangPresentation.retryWaiting(report))
    }

    @Test("在等重试：写已失败几次、几点自动重试，时刻取较晚的重试时刻")
    func retrySchedule() {
        let report = sampleReport(
            submitAt: "2026-12-08T02:00:00Z", nextTryAt: "2026-12-09T03:00:00Z", attempts: 2,
            lastError: "上游暂时不可用，稍后重试")
        #expect(WeizhangPresentation.retryWaiting(report))
        #expect(
            WeizhangPresentation.schedule(for: report)
                == "已失败 2 次，将在 \(local("2026-12-09T03:00:00Z")) 自动重试")
        #expect(WeizhangPresentation.errorLine(for: report) == "上游暂时不可用，稍后重试")
    }

    @Test("canEdit：只有待提交与失败可以改")
    func canEditStatuses() {
        #expect(WeizhangPresentation.canEdit(sampleReport(status: .scheduled)))
        #expect(WeizhangPresentation.canEdit(sampleReport(status: .failed)))
        #expect(!WeizhangPresentation.canEdit(sampleReport(status: .submitting)))
        #expect(!WeizhangPresentation.canEdit(sampleReport(status: .submitted)))
    }

    @Test("提交中：正在提交…，没有失败原因")
    func submittingSchedule() {
        let report = sampleReport(status: .submitting, attempts: 1)
        #expect(WeizhangPresentation.schedule(for: report) == "正在提交…")
        #expect(WeizhangPresentation.errorLine(for: report) == nil)
    }

    @Test("提交失败：不会再自动重试，并带着原因；身上留着的旧重试时刻不能当真")
    func failedSchedule() {
        let report = sampleReport(
            status: .failed, nextTryAt: "2026-12-09T03:00:00Z", attempts: 5, lastError: "举报人资料不完整")
        #expect(!WeizhangPresentation.retryWaiting(report))
        #expect(WeizhangPresentation.schedule(for: report) == "已失败 5 次，不会再自动重试")
        #expect(WeizhangPresentation.errorLine(for: report) == "举报人资料不完整")
    }

    @Test("已提交的没有进度那一行")
    func submittedHasNoSchedule() {
        let report = sampleReport(status: .submitted)
        #expect(WeizhangPresentation.schedule(for: report).isEmpty)
        #expect(WeizhangPresentation.errorLine(for: report) == nil)
    }

    @Test("失败了但服务器没给原因：不写那一行，不编一句")
    func failedWithoutReason() {
        let report = sampleReport(status: .failed, attempts: 3, lastError: "")
        #expect(WeizhangPresentation.errorLine(for: report) == nil)
    }

    @Test("待提交且没在等重试时，旧的失败原因不写")
    func staleErrorHidden() {
        let report = sampleReport(attempts: 1, lastError: "上一次的原因")
        #expect(WeizhangPresentation.errorLine(for: report) == nil)
    }

    @Test("违法时间与地点连成一行")
    func whereLine() {
        let report = sampleReport()
        #expect(WeizhangPresentation.whereLine(for: report) == "2026-12-07 08:15:30 · 示例大道与示例路交叉口")
    }

    @Test("上游记录的时间与地点连成一行，没给的项不占位")
    func recordWhereLine() {
        #expect(WeizhangPresentation.whereLine(for: sampleRecord()) == "2026-12-06 08:15:30 · 示例大道 1 号")
        #expect(WeizhangPresentation.whereLine(for: sampleRecord(location: "")) == "2026-12-06 08:15:30")
        #expect(WeizhangPresentation.whereLine(for: sampleRecord(illegalTime: "")) == "示例大道 1 号")
        #expect(WeizhangPresentation.whereLine(for: sampleRecord(location: "", illegalTime: "")).isEmpty)
    }

    @Test("上游记录的编号与查询码连成一行，没给的项不占位")
    func recordNumbersLine() {
        #expect(WeizhangPresentation.numbersLine(for: sampleRecord("7")) == "举报编号 FX7 · 查询码 Q7")
        #expect(WeizhangPresentation.numbersLine(for: sampleRecord("7", queryCode: "")) == "举报编号 FX7")
        #expect(WeizhangPresentation.numbersLine(for: sampleRecord("7", reportNum: "")) == "查询码 Q7")
        #expect(WeizhangPresentation.numbersLine(for: sampleRecord("7", reportNum: "", queryCode: "")).isEmpty)
    }

    @Test("标签的完整说法：名字加数量，没有数量就只有名字")
    func menuTitle() {
        #expect(WeizhangPresentation.menuTitle("待提交", badge: 3) == "待提交 3")
        #expect(WeizhangPresentation.menuTitle("待提交", badge: 0) == "待提交 0")
        #expect(WeizhangPresentation.menuTitle("受理中", badge: nil) == "受理中")
    }

    @Test("识别读数：时间在前、位置在后；位置写成经度、纬度，没读到的项留空")
    func readouts() {
        let both = WeizhangPresentation.readouts(for: sampleFrameResult())
        #expect(both.map(\.kind) == [.time, .place])
        #expect(both.map(\.label) == ["识别时间", "识别位置"])
        #expect(both.map(\.value) == ["2026-12-06 08:11:30", "经度 113.5，纬度 22.5"])

        let timeOnly = WeizhangPresentation.readouts(for: sampleFrameResult(hasGPS: false, gpsText: ""))
        #expect(timeOnly[1].value.isEmpty)

        let nothing = WeizhangPresentation.readouts(for: sampleFrameResult(time: "", hasGPS: false))
        #expect(nothing.map(\.value) == ["", ""])
    }

    @Test("OCR 的原文只在与最终采用的值不一样时才多显示一行")
    func readoutShowsRawOnlyWhenItDiffers() {
        let same = WeizhangPresentation.readouts(for: sampleFrameResult())
        #expect(same[0].showsRaw == false)
        // 位置：最终值是「经度 …，纬度 …」，原文是水印上的写法，总是不同，要给用户对照。
        #expect(same[1].showsRaw)

        let garbled = WeizhangPresentation.readouts(
            for: sampleFrameResult(time: "", hasGPS: false, timeText: "乱七八糟", gpsText: ""))
        #expect(garbled[0].showsRaw)
        #expect(garbled[0].raw == "乱七八糟")
        #expect(!garbled[1].showsRaw)
    }

    // MARK: 违法位置

    private func place(address: String, error: String? = nil) -> WeizhangPlace {
        WeizhangPlace(
            wgs84: WeizhangLatLng(lat: 22.5431, lng: 114.0579), gcj02: WeizhangLatLng(lat: 22.5402, lng: 114.0637),
            address: address, addressError: error)
    }

    @Test("地图下面那一行：定位中、还没有位置、有地址、没地址时的原因与兜底")
    func locationCaption() {
        #expect(
            WeizhangPresentation.locationCaption(place: nil, locating: true)
                == .init(text: "正在定位…", isMuted: false))
        #expect(
            WeizhangPresentation.locationCaption(place: nil, locating: false)
                == .init(text: "点击地图，选择违法发生的位置（可选）", isMuted: true))
        #expect(
            WeizhangPresentation.locationCaption(place: place(address: "示例大道 靠近示例路约 30 米"), locating: false)
                == .init(text: "示例大道 靠近示例路约 30 米", isMuted: false))
        #expect(
            WeizhangPresentation.locationCaption(place: place(address: "", error: "腾讯地图的额度用完了"), locating: false)
                == .init(text: "腾讯地图的额度用完了", isMuted: false))
        #expect(
            WeizhangPresentation.locationCaption(place: place(address: "", error: ""), locating: false)
                == .init(text: "没有查到这个位置的地址", isMuted: false))
    }

    @Test("正在定位时，旧位置的地址不显示")
    func locatingHidesTheOldAddress() {
        #expect(
            WeizhangPresentation.locationCaption(place: place(address: "旧地址"), locating: true).text == "正在定位…")
    }

    // MARK: 起止点与截图

    @Test("进度条下面写「现在 / 全长」")
    func playbackTime() {
        #expect(WeizhangPresentation.playbackTime(current: 12.5, length: 90) == "0:12.5 / 1:30.0")
        #expect(WeizhangPresentation.playbackTime(current: 0, length: 0) == "0:00.0 / 0:00.0")
    }

    @Test("起止点：写区间、长度与估算的大小")
    func clipSummary() {
        #expect(
            WeizhangPresentation.clipSummary(start: 3, end: 14.5, estimateBytes: 38 * 1_048_576)
                == "起点 0:03.0 · 终点 0:14.5 · 共 11.5 秒，约 38 MB")
        // 时刻向下取到十分之一秒：30.25 写成 30.2，不会写出比实际更晚的时刻。
        #expect(
            WeizhangPresentation.clipSummary(start: 12.5, end: 30.25, estimateBytes: 0)
                == "起点 0:12.5 · 终点 0:30.2 · 共 17.8 秒")
    }

    @Test("起止点：不知道大小就不猜；终点不在起点之后就直说")
    func clipSummaryWithoutASizeOrWithABadRange() {
        #expect(!WeizhangPresentation.clipSummary(start: 3, end: 14.5, estimateBytes: 0).contains("约"))
        #expect(
            WeizhangPresentation.clipSummary(start: 20, end: 10, estimateBytes: 5 * 1_048_576)
                == "起点 0:20.0 · 终点 0:10.0 · 终点要在起点之后")
        #expect(
            WeizhangPresentation.clipSummary(start: 5, end: 5, estimateBytes: 0)
                == "起点 0:05.0 · 终点 0:05.0 · 终点要在起点之后")
    }

    @Test("片段预计超过服务器的上限才警告，恰好等于上限不算")
    func clipTooLargeWarning() {
        let limit: Int64 = 150 * 1_048_576
        #expect(WeizhangPresentation.clipTooLargeWarning(estimateBytes: limit, limitBytes: limit) == nil)
        #expect(WeizhangPresentation.clipTooLargeWarning(estimateBytes: 0, limitBytes: limit) == nil)
        let warning = WeizhangPresentation.clipTooLargeWarning(estimateBytes: 180 * 1_048_576, limitBytes: limit)
        #expect(warning == "这一段预计有 180 MB，超过了 150 MB 的上限，请把起点和终点靠近一些。")
    }

    @Test("起止点在进度条上的位置：夹在 0 到 1 之间，终点不会跑到起点前面")
    func rangeFractions() {
        #expect(WeizhangPresentation.rangeFractions(start: 10, end: 40, length: 100) == (0.1, 0.4))
        #expect(WeizhangPresentation.rangeFractions(start: -5, end: 500, length: 100) == (0, 1))
        #expect(WeizhangPresentation.rangeFractions(start: 60, end: 20, length: 100) == (0.6, 0.6))
        #expect(WeizhangPresentation.rangeFractions(start: 1, end: 2, length: 0) == (0, 0))
    }

    @Test("放大截图时写它取自视频的哪一刻与分辨率")
    func shotDetail() {
        let shot = ReportShot(id: 1, jpeg: Data(), time: 65.5, width: 3840, height: 2160)
        #expect(WeizhangPresentation.shotDetail(shot) == "视频 1:05.5 处 · 3840×2160")
    }
}
