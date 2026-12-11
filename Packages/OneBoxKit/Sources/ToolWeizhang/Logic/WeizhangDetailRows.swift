import Foundation
import OneBoxCore

/// WeizhangDetail 是详情弹层要显示的东西：一条举报；从举报记录点进来时再带上那条记录，状态以上游的审核结果为准。
public struct WeizhangDetail: Equatable, Sendable, Identifiable {
    public let report: WeizhangReport
    public let record: WeizhangRecordItem?

    public var id: Int { report.id }

    public init(report: WeizhangReport, record: WeizhangRecordItem? = nil) {
        self.report = report
        self.record = record
    }
}

/// WeizhangDetailRow 是举报详情里的一行：说的是什么、值是什么。
public struct WeizhangDetailRow: Equatable, Sendable, Identifiable {
    /// Key 是行的名字：界面测试靠它认出某一行，原始值与 Web 的 `data-detail-row` 一致。
    public enum Key: String, Sendable {
        case time
        case type
        case plate
        case address = "addr"
        case locate
        case coordinates = "coords"
        case description
        case clip
        case source
        case created
        case planned
        case submitted
        case expires
        case error
        case reportNumber = "report-num"
        case queryCode = "query-code"
        case reported
        case reason
    }

    public let key: Key
    public let label: String
    public let value: String

    public var id: String { key.rawValue }

    /// isDanger 说这一行要用红色：本地提交失败的原因，和上游审核不通过的原因。
    public var isDanger: Bool { key == .error || key == .reason }
}

extension WeizhangPresentation {
    /// detailRows 是举报详情里列出的各行，逐行对应 Web `ReportDetail.vue` 的 `rows`：
    /// 提交前能知道的几项总是有；计划提交的时刻只在待提交时写、提交时间与视频保留期限只有提交成功的才有；
    /// 从举报记录点进来时（`record` 不为空）再补上上游才知道的编号、查询码、受理时间与未通过的原因。
    /// 没填的项（比如补充描述、定位地址）不占一行。
    public static func detailRows(for report: WeizhangReport, record: WeizhangRecordItem? = nil)
        -> [WeizhangDetailRow]
    {
        var rows: [WeizhangDetailRow] = [
            WeizhangDetailRow(key: .time, label: WeizhangMessages.detailTime, value: report.illegalTime),
            WeizhangDetailRow(key: .type, label: WeizhangMessages.detailType, value: report.reportTypeLabel),
            WeizhangDetailRow(
                key: .plate, label: WeizhangMessages.detailPlate,
                value: WeizhangMessages.detailPlateValue(plate: report.carNum, type: report.carTypeLabel)),
            WeizhangDetailRow(key: .address, label: WeizhangMessages.detailAddress, value: report.illegalAddr),
            WeizhangDetailRow(key: .locate, label: WeizhangMessages.detailLocate, value: report.locateAddr),
            WeizhangDetailRow(
                key: .coordinates, label: WeizhangMessages.detailCoordinates,
                value: WeizhangFormat.coordinates(lat: report.lat, lng: report.lng)),
            WeizhangDetailRow(key: .description, label: WeizhangMessages.detailDescription, value: report.description),
            WeizhangDetailRow(
                key: .clip, label: WeizhangMessages.detailClip,
                value: WeizhangMessages.detailClipValue(
                    start: WeizhangFormat.videoTime(report.clipStart), end: WeizhangFormat.videoTime(report.clipEnd),
                    span: WeizhangFormat.span(report.clipEnd - report.clipStart))),
            WeizhangDetailRow(
                key: .source, label: WeizhangMessages.detailSource,
                value: WeizhangMessages.detailSourceValue(
                    name: report.videoName, size: Format.bytes(Double(report.videoSize)))),
            WeizhangDetailRow(
                key: .created, label: WeizhangMessages.detailCreated, value: Format.dateTime(report.createdAt)),
        ]
        if report.status == .scheduled {
            rows.append(
                WeizhangDetailRow(
                    key: .planned, label: WeizhangMessages.detailPlanned,
                    value: Format.dateTime(WeizhangFormat.nextAttemptAt(report))))
        }
        if let submitted = report.submittedAt, !submitted.isEmpty {
            rows.append(
                WeizhangDetailRow(
                    key: .submitted, label: WeizhangMessages.detailSubmitted, value: Format.dateTime(submitted)))
        }
        if let expires = report.expiresAt, !expires.isEmpty {
            rows.append(
                WeizhangDetailRow(
                    key: .expires, label: WeizhangMessages.detailExpires, value: Format.dateTime(expires)))
        }
        if !report.lastError.isEmpty {
            rows.append(WeizhangDetailRow(key: .error, label: WeizhangMessages.detailError, value: report.lastError))
        }
        if let record {
            rows += [
                WeizhangDetailRow(
                    key: .reportNumber, label: WeizhangMessages.detailReportNumber, value: record.reportNum),
                WeizhangDetailRow(key: .queryCode, label: WeizhangMessages.detailQueryCode, value: record.queryCode),
                WeizhangDetailRow(key: .reported, label: WeizhangMessages.detailReportedAt, value: record.reportTime),
                WeizhangDetailRow(key: .reason, label: WeizhangMessages.detailReason, value: record.failureReason),
            ]
        }
        return rows.filter { !WeizhangFormat.trimmed($0.value).isEmpty }
    }

    /// detailStatus 是详情顶上的状态：从举报记录点进来时以上游的审核结果为准，否则是本地的提交状态。
    public static func detailStatus(for report: WeizhangReport, record: WeizhangRecordItem?) -> String {
        record?.status ?? report.status.rawValue
    }
}
