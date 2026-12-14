import Foundation
import OneBoxCore

/// WeizhangPresentation 是待提交的举报在界面上怎么说：逐条对应 Web 的 `ReportRow.vue`。
public enum WeizhangPresentation {
    /// retryWaiting 说这条举报是不是在排队等自动重试：暂时性的失败让举报回到 `scheduled` 并记下重试时刻；
    /// `failed` 是不会再自动重试的，它身上可能还留着更早一次的重试时刻，不能当真。
    public static func retryWaiting(_ report: WeizhangReport) -> Bool {
        guard report.status == .scheduled, let retry = report.nextTryAt else { return false }
        return !retry.isEmpty
    }

    /// schedule 是卡片上那一行进度：什么时候自动提交、失败了几次、会不会再试。已提交的没有这一行。
    public static func schedule(for report: WeizhangReport) -> String {
        switch report.status {
        case .scheduled:
            let time = Format.dateTime(WeizhangFormat.nextAttemptAt(report))
            return retryWaiting(report)
                ? WeizhangMessages.retryAt(attempts: report.attempts, time: time)
                : WeizhangMessages.autoSubmitAt(time)
        case .submitting:
            return WeizhangMessages.submittingNow
        case .failed:
            return WeizhangMessages.noMoreRetry(attempts: report.attempts)
        default:
            return ""
        }
    }

    /// errorLine 是失败的原因：失败了，或在等重试时才写，且服务器真给了原因。
    public static func errorLine(for report: WeizhangReport) -> String? {
        guard report.status == .failed || retryWaiting(report), !report.lastError.isEmpty else { return nil }
        return report.lastError
    }

    /// canSubmit 说这条举报能不能「立即举报」：在等约定的时刻，或失败了想再来一次；正在提交的、已经提交的都不行
    /// （再提交一次上游会当成重复举报）。
    public static func canSubmit(_ report: WeizhangReport) -> Bool {
        report.status == .scheduled || report.status == .failed
    }

    /// canDelete 说这条举报能不能删：正在提交的不能，后台那一刻正在把它交给上游。
    public static func canDelete(_ report: WeizhangReport) -> Bool {
        report.status != .submitting
    }

    /// canEdit 说这条举报能不能改字段：待提交与失败可以，提交中与已提交的不行（与 `ReportEditNavigation.canEdit` 相同，详情按钮读它）。
    public static func canEdit(_ report: WeizhangReport) -> Bool {
        ReportEditNavigation.canEdit(report)
    }

    /// submitTitle 是「提交」那个按钮上的字：失败了的是「重新举报」，其余是「立即举报」；等着确认时是「确认举报」。
    public static func submitTitle(for report: WeizhangReport, confirming: Bool) -> String {
        if confirming { return WeizhangMessages.confirmSubmit }
        return report.status == .failed ? WeizhangMessages.submitAgain : WeizhangMessages.submitNow
    }

    /// whereLine 是「违法时间 · 违法地点」。
    public static func whereLine(for report: WeizhangReport) -> String {
        "\(report.illegalTime) · \(report.illegalAddr)"
    }

    /// whereLine 是上游记录的「违法时间 · 违法地点」：上游没给的项不占位。
    public static func whereLine(for record: WeizhangRecordItem) -> String {
        [record.illegalTime, record.location].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// numbersLine 是上游记录的举报编号与查询码，没给的项不占位；两项都没有就是空串。
    public static func numbersLine(for record: WeizhangRecordItem) -> String {
        var parts: [String] = []
        if !record.reportNum.isEmpty { parts.append(WeizhangMessages.reportNumber(record.reportNum)) }
        if !record.queryCode.isEmpty { parts.append(WeizhangMessages.queryCode(record.queryCode)) }
        return parts.joined(separator: " · ")
    }

    /// menuTitle 是标签的完整说法：标签名加数量（没有数量就只有名字）。读屏软件读它，字放得很大时的菜单里也用它。
    public static func menuTitle(_ title: String, badge: Int?) -> String {
        guard let badge else { return title }
        return "\(title) \(badge)"
    }

    // MARK: 违法位置

    /// LocationCaption 是地图下面那一行字：说的是什么，以及是不是还只是提示（还没有位置时灰一点，有了位置就是正文的颜色）。
    public struct LocationCaption: Equatable, Sendable {
        public let text: String
        public let isMuted: Bool
    }

    /// locationCaption 对应 Web `LocationPicker` 的 `caption`：定位中说在定位，没有位置时提示去点地图，
    /// 有位置时写地址；查不到地址就写服务器给的原因，原因也没有才写一句兜底的话。
    public static func locationCaption(place: WeizhangPlace?, locating: Bool) -> LocationCaption {
        if locating { return LocationCaption(text: WeizhangMessages.locating, isMuted: false) }
        guard let place else { return LocationCaption(text: WeizhangMessages.pickLocation, isMuted: true) }
        if !place.address.isEmpty { return LocationCaption(text: place.address, isMuted: false) }
        if let reason = place.addressError, !reason.isEmpty { return LocationCaption(text: reason, isMuted: false) }
        return LocationCaption(text: WeizhangMessages.addressUnknown, isMuted: false)
    }

    // MARK: 起止点与截图

    /// playbackTime 是进度条下面那一行：现在播到哪里 / 视频一共多长。
    public static func playbackTime(current: Double, length: Double) -> String {
        "\(WeizhangFormat.videoTime(current)) / \(WeizhangFormat.videoTime(length))"
    }

    /// clipSummary 是起止点下面那一行：起点与终点；区间有效时再写长度与估算的大小，终点不在起点之后就指出来。
    public static func clipSummary(start: Double, end: Double, estimateBytes: Int64) -> String {
        let range = WeizhangMessages.clipRange(
            start: WeizhangFormat.videoTime(start), end: WeizhangFormat.videoTime(end))
        guard end > start else { return WeizhangMessages.clipInvalid(range: range) }
        let size =
            estimateBytes > 0 ? WeizhangMessages.clipSizeEstimate(Format.bytes(Double(estimateBytes))) : ""
        return WeizhangMessages.clipSummary(range: range, span: WeizhangFormat.span(end - start), size: size)
    }

    /// clipTooLargeWarning 在估算的片段大小超过服务器接受的上限时给出一句警告，没超就是 nil。
    public static func clipTooLargeWarning(estimateBytes: Int64, limitBytes: Int64) -> String? {
        guard estimateBytes > limitBytes else { return nil }
        return WeizhangMessages.clipTooLarge(
            estimate: Format.bytes(Double(estimateBytes)), limit: Format.bytes(Double(limitBytes)))
    }

    /// rangeFractions 是起止点在进度条上的位置（0 到 1）：视频长度还不知道时两头都在 0。
    public static func rangeFractions(start: Double, end: Double, length: Double) -> (from: Double, to: Double) {
        guard length > 0 else { return (0, 0) }
        func fraction(_ time: Double) -> Double { min(1, max(0, time / length)) }
        let from = fraction(start)
        return (from, max(from, fraction(end)))
    }

    /// shotDetail 是放大截图时标题下面那一行：它取自视频的哪一刻、原始分辨率多大。
    public static func shotDetail(_ shot: ReportShot) -> String {
        WeizhangMessages.shotDetail(time: WeizhangFormat.videoTime(shot.time), width: shot.width, height: shot.height)
    }

    // MARK: 首帧识别

    /// recognitionSummary 是首帧识别完以后对用户说的话：读出了时间与位置的哪几项，缺的那一项怎么补。
    /// 对应 Web `useReportEditor` 的 `describeRecognition`。
    public static func recognitionSummary(_ result: WeizhangFrameResult) -> String {
        let gotTime = !result.time.isEmpty
        switch (gotTime, result.hasGPS) {
        case (true, true): return WeizhangMessages.recognizedBoth
        case (true, false): return WeizhangMessages.recognizedTimeOnly
        case (false, true): return WeizhangMessages.recognizedPlaceOnly
        case (false, false): return WeizhangMessages.recognizedNothing
        }
    }

    /// Readout 是首帧识别读到的一项，摆在画面下面让用户对着画面核对。
    public struct Readout: Equatable, Sendable {
        public enum Kind: Sendable, Hashable { case time, place }

        public let kind: Kind
        public let label: String
        /// value 是最终采用的值；没读出来是空串，界面写「没有识别出」。
        public let value: String
        /// raw 是 OCR 读到的原文。
        public let raw: String

        /// showsRaw 说要不要多显示一行原文：和最终采用的值一样的话多一行是噪音，不一样才需要对照。
        public var showsRaw: Bool { !raw.isEmpty && raw != value }
    }

    /// readouts 是识别结果的两项：时间在前、位置在后，与行车记录仪水印的排法一样（左时间、右位置），核对时视线不用来回找。
    public static func readouts(for result: WeizhangFrameResult) -> [Readout] {
        [
            Readout(kind: .time, label: WeizhangMessages.readoutTime, value: result.time, raw: result.timeText),
            Readout(
                kind: .place, label: WeizhangMessages.readoutPlace,
                value: result.hasGPS
                    ? WeizhangMessages.readoutPlaceValue(
                        lng: WeizhangFormat.degrees(result.lng), lat: WeizhangFormat.degrees(result.lat))
                    : "",
                raw: result.gpsText),
        ]
    }
}
