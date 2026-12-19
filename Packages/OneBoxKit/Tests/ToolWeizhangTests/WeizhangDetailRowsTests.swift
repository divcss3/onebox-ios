import Foundation
import OneBoxCore
import Testing

@testable import ToolWeizhang

/// 举报详情里列哪几行、各写什么：逐条对应 Web `ReportDetail.test.ts`。
struct WeizhangDetailRowsTests {
    private func rows(_ report: WeizhangReport, _ record: WeizhangRecordItem? = nil) -> [WeizhangDetailRow] {
        WeizhangPresentation.detailRows(for: report, record: record)
    }

    private func value(_ rows: [WeizhangDetailRow], _ key: WeizhangDetailRow.Key) -> String? {
        rows.first { $0.key == key }?.value
    }

    @Test("标题是车牌与举报类型")
    func title() {
        let report = detailReport()
        #expect(WeizhangMessages.detailTitle(plate: report.carNum, type: report.reportTypeLabel) == "粤B11111 · 变道不打灯")
    }

    @Test("填了的都列出来")
    func listsWhatWasFilledIn() {
        let list = rows(detailReport())
        #expect(value(list, .time) == "2026-11-20 10:00:00")
        #expect(value(list, .type) == "变道不打灯")
        #expect(value(list, .plate) == "粤B11111（小型汽车号牌）")
        #expect(value(list, .address) == "深南大道与益田路交叉口")
        #expect(value(list, .locate) == "广东省深圳市福田区深南大道")
        #expect(value(list, .coordinates) == "22.543100, 114.057900")
        #expect(value(list, .description) == "变道没有打灯")
        #expect(value(list, .clip) == "0:03.0 至 0:14.5（11.5 秒）")
        #expect(value(list, .source) == "DRIVE0001.MP4（5 MB）")
        #expect(value(list, .created) == Format.dateTime("2026-11-20T04:30:00Z"))
    }

    @Test("每一行的名字写得和 Web 一样")
    func labels() {
        let list = rows(detailReport(status: .failed, lastError: "车牌号格式不对"))
        let labels = Dictionary(uniqueKeysWithValues: list.map { ($0.key, $0.label) })
        #expect(labels[.time] == "违法时间")
        #expect(labels[.type] == "违法类型")
        #expect(labels[.plate] == "车牌")
        #expect(labels[.address] == "违法地址")
        #expect(labels[.locate] == "定位地址")
        #expect(labels[.coordinates] == "坐标")
        #expect(labels[.description] == "补充描述")
        #expect(labels[.clip] == "视频片段")
        #expect(labels[.source] == "原视频")
        #expect(labels[.created] == "保存时间")
        #expect(labels[.error] == "失败原因")
    }

    @Test("没填的项不占一行")
    func leavesOutWhatWasNotFilledIn() {
        let list = rows(detailReport(description: "", locateAddr: ""))
        #expect(value(list, .description) == nil)
        #expect(value(list, .locate) == nil)
        let noPosition = rows(detailReport(lat: 0, lng: 0))
        #expect(value(noPosition, .coordinates) == nil)
        let blank = rows(detailReport(description: "   ", locateAddr: " \n"))
        #expect(value(blank, .description) == nil, "只有空白也算没填")
        #expect(value(blank, .locate) == nil)
    }

    @Test("在等的举报写明哪一刻会提交")
    func saysWhenAWaitingReportWillBeSubmitted() {
        let list = rows(detailReport(status: .scheduled, submitAt: "2026-11-22T22:00:00Z"))
        #expect(value(list, .planned) == Format.dateTime("2026-11-22T22:00:00Z"))
        #expect(list.first { $0.key == .planned }?.label == "计划提交")
    }

    @Test("暂时失败、在等重试的举报写的是重试的时刻，不是当初约定的时刻")
    func saysWhenItWillBeTriedAgain() {
        let list = rows(
            detailReport(
                status: .scheduled, attempts: 1, lastError: "上游暂时不可用", nextTryAt: "2026-11-23T07:00:00Z",
                submitAt: "2026-11-20T22:00:00Z"))
        #expect(value(list, .planned) == Format.dateTime("2026-11-23T07:00:00Z"))
        #expect(value(list, .error) == "上游暂时不可用")
    }

    @Test("正在提交的不写计划提交的时刻")
    func noPlanForAReportGoingOutNow() {
        #expect(value(rows(detailReport(status: .submitting)), .planned) == nil)
    }

    @Test("失败的原因用红色写")
    func theReasonOfAFailureIsInTheColourOfAnError() {
        let list = rows(detailReport(status: .failed, lastError: "车牌号格式不对"))
        let row = list.first { $0.key == .error }
        #expect(row?.value == "车牌号格式不对")
        #expect(row?.isDanger == true)
        #expect(list.filter(\.isDanger).map(\.key) == [.error], "只有这一行是红的")
    }

    @Test("提交成功的写明哪一刻出去的、视频与截图保留到哪一刻")
    func saysWhenItWentOutAndUntilWhenItIsKept() {
        let list = rows(
            detailReport(status: .submitted, submittedAt: "2026-11-21T01:30:00Z", expiresAt: "2026-12-01T01:30:00Z"))
        #expect(value(list, .submitted) == Format.dateTime("2026-11-21T01:30:00Z"))
        #expect(value(list, .expires) == Format.dateTime("2026-12-01T01:30:00Z"))
        #expect(list.first { $0.key == .submitted }?.label == "提交时间")
        #expect(list.first { $0.key == .expires }?.label == "视频保留至")
        #expect(value(list, .planned) == nil)
    }

    @Test("还在等的举报没有提交与保留这两行")
    func noSubmissionRowsWhileWaiting() {
        let list = rows(detailReport())
        #expect(value(list, .submitted) == nil)
        #expect(value(list, .expires) == nil)
    }

    @Test("不是从举报记录点进来的：没有上游才知道的几行")
    func nothingOfTheUpstreamsWithoutARecord() {
        let list = rows(detailReport())
        for key in [WeizhangDetailRow.Key.reportNumber, .queryCode, .reported, .reason] {
            #expect(value(list, key) == nil)
        }
    }

    @Test("从举报记录点进来：状态以上游的审核结果为准，并补上它知道的编号与时间")
    func goesByTheUpstreamsVerdictFromARecord() {
        let report = detailReport(status: .submitted, submittedAt: "2026-11-21T01:30:00Z")
        let record = sampleRecord("1001", status: "3", reportNum: "NUM-1001", queryCode: "CODE-1001")
        let list = rows(report, record)
        #expect(value(list, .reportNumber) == "NUM-1001")
        #expect(value(list, .queryCode) == "CODE-1001")
        #expect(value(list, .reported) == "2026-12-06 09:30:12")
        #expect(value(list, .reason) == nil, "没有未通过的原因就不写")
        #expect(WeizhangPresentation.detailStatus(for: report, record: record) == "3")
        #expect(WeizhangFormat.describeStatus("3").label == "审核通过")
        #expect(WeizhangPresentation.detailStatus(for: report, record: nil) == "submitted")
    }

    @Test("上游退回的举报：未通过的原因用红色写")
    func theReasonTheUpstreamTurnedItDownIsInTheColourOfAnError() {
        let record = sampleRecord("1001", status: "4", failureReason: "证据不清晰")
        let list = rows(detailReport(status: .submitted), record)
        let row = list.first { $0.key == .reason }
        #expect(row?.value == "证据不清晰")
        #expect(row?.label == "未通过原因")
        #expect(row?.isDanger == true)
        #expect(
            WeizhangFormat.describeStatus(WeizhangPresentation.detailStatus(for: detailReport(), record: record)).label
                == "审核未通过")
    }

    @Test("各行的先后：本地的在前，上游才知道的在后")
    func order() {
        let report = detailReport(
            status: .scheduled, attempts: 1, lastError: "上游暂时不可用", nextTryAt: "2026-11-23T07:00:00Z",
            submittedAt: "2026-11-21T01:30:00Z", expiresAt: "2026-12-01T01:30:00Z")
        let record = sampleRecord("1001", status: "4", failureReason: "证据不清晰")
        #expect(
            rows(report, record).map(\.key.rawValue) == [
                "time", "type", "plate", "addr", "locate", "coords", "description", "clip", "source", "created",
                "planned", "submitted", "expires", "error", "report-num", "query-code", "reported", "reason",
            ])
    }

    @Test("视频与截图的地址与 Web 一致，都在 /api 之后")
    func mediaPaths() {
        #expect(WeizhangMedia.videoPath(report: 9) == "/weizhang/reports/9/video")
        #expect(WeizhangMedia.shotPath(report: 9, seq: 1) == "/weizhang/reports/9/shots/1")
        #expect(WeizhangMedia.shotPath(report: 9, seq: 3) == "/weizhang/reports/9/shots/3")
    }

    @Test("详情的身份就是举报的编号：同一条举报换了状态，仍是同一个详情")
    func detailIdentity() {
        #expect(WeizhangDetail(report: detailReport(id: 4)).id == 4)
        #expect(
            WeizhangDetail(report: detailReport(id: 4, status: .failed)).id
                == WeizhangDetail(report: detailReport(id: 4)).id)
    }
}
