import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// ReportEditModel 是改一条已保存举报的表单：字段与校验和新建时相同，但不碰视频与截图。
@MainActor @Observable
public final class ReportEditModel: Identifiable {
    /// ErrorKey 是校验错误属于哪一项（没有视频、起止点与截图）。
    public enum ErrorKey: Int, CaseIterable, Sendable {
        case illegalTime, place, carNum, illegalAddr, description
    }

    public let reportID: Int
    public nonisolated let id = UUID()
    public var form: ReportForm
    public private(set) var place: WeizhangPlace?
    public private(set) var locating = false
    public private(set) var saving = false
    public private(set) var attempted = false
    /// failure 是保存失败时服务器的原话，写在表单最上面。
    public private(set) var failure: String?

    @ObservationIgnored public var onSaved: (@MainActor (WeizhangReport) -> Void)?

    private let geoAPI: any WeizhangGeoAPI
    private let reportsAPI: any WeizhangReportsAPI
    private let toasts: ToastCenter
    private let locateGate = LatestGate()
    @ObservationIgnored private var bootstrapTask: Task<Void, Never>?

    public init(
        report: WeizhangReport, geoAPI: any WeizhangGeoAPI, reportsAPI: any WeizhangReportsAPI, toasts: ToastCenter
    ) {
        reportID = report.id
        self.geoAPI = geoAPI
        self.reportsAPI = reportsAPI
        self.toasts = toasts
        form = ReportForm(
            illegalTime: report.illegalTime, carNum: report.carNum, carType: report.carType,
            reportType: report.reportType, illegalAddr: report.illegalAddr, locateAddr: report.locateAddr,
            description: report.description)
        bootstrapTask = Task { [weak self] in
            await self?.bootstrapPlace(lat: report.lat, lng: report.lng)
        }
    }

    isolated deinit {
        bootstrapTask?.cancel()
    }

    /// waitForBootstrap 等初始定位落地，测试用。
    func waitForBootstrap() async {
        await bootstrapTask?.value
    }

    private func bootstrapPlace(lat: Double, lng: Double) async {
        await locate(WeizhangLatLng(lat: lat, lng: lng), from: .wgs84)
    }

    // MARK: 位置

    /// pick 是用户在地图上点了一个位置（火星坐标）。
    public func pick(_ point: WeizhangLatLng) async {
        await locate(point, from: .gcj02)
    }

    /// relocateFromCoordinates 按当前保存的 WGS-84 坐标重新查地址（对应 Web 定位地址旁的「定位」）。
    public func relocateFromCoordinates() async {
        guard let place else { return }
        await locate(place.wgs84, from: .wgs84)
    }

    private func locate(_ point: WeizhangLatLng, from system: WeizhangCoordinateSystem) async {
        let ticket = locateGate.begin()
        locating = true
        do {
            let found = try await geoAPI.locate(point, from: system)
            guard locateGate.isCurrent(ticket) else { return }
            place = found
        } catch {
            guard locateGate.isCurrent(ticket), !(error is CancellationError) else { return }
            toasts.error(describeError(error, fallback: WeizhangMessages.locateFailed))
        }
        if locateGate.isCurrent(ticket) { locating = false }
    }

    // MARK: 校验

    public var errors: [ErrorKey: String] {
        var found: [ErrorKey: String] = [:]
        let time = form.illegalTime.trimmingCharacters(in: .whitespacesAndNewlines)
        if time.isEmpty {
            found[.illegalTime] = WeizhangMessages.errorIllegalTime
        } else if !WeizhangFormat.isIllegalTime(time) {
            found[.illegalTime] = WeizhangMessages.errorIllegalTimeFormat
        }
        if place == nil { found[.place] = WeizhangMessages.errorPlace }
        if PlateValidation.validate(form.carNum) == nil { found[.carNum] = WeizhangMessages.errorCarNum }
        if trimmed(form.illegalAddr).isEmpty { found[.illegalAddr] = WeizhangMessages.errorIllegalAddr }
        if ReportEditorModel.runeCount(trimmed(form.description)) > ReportEditorModel.maxDescriptionCharacters {
            found[.description] = WeizhangMessages.errorDescription(max: ReportEditorModel.maxDescriptionCharacters)
        }
        return found
    }

    public var visibleErrors: [ErrorKey: String] { attempted ? errors : [:] }

    public var problems: [String] {
        let shown = visibleErrors
        return ErrorKey.allCases.compactMap { shown[$0] }
    }

    // MARK: 保存

    /// submit 校验通过才发 `PUT /reports/:id`；成功回 true 并提示，失败把服务器的原话写在表单里。
    @discardableResult
    public func submit() async -> Bool {
        attempted = true
        failure = nil
        guard !saving, errors.isEmpty, let body = buildUpdate() else { return false }
        saving = true
        defer { saving = false }
        do {
            let updated = try await reportsAPI.updateReport(id: reportID, body)
            toasts.success(WeizhangMessages.savedChanges)
            onSaved?(updated)
            return true
        } catch {
            if Task.isCancelled || error is CancellationError { return false }
            failure = describeError(error)
            return false
        }
    }

    func buildUpdate() -> WeizhangReportUpdate? {
        guard let place, let carNum = PlateValidation.validate(form.carNum) else { return nil }
        return WeizhangReportUpdate(
            carNum: carNum, carType: form.carType, reportType: form.reportType,
            illegalAddr: trimmed(form.illegalAddr), locateAddr: trimmed(form.locateAddr),
            description: trimmed(form.description), illegalTime: trimmed(form.illegalTime),
            lat: place.wgs84.lat, lng: place.wgs84.lng)
    }

    /// formState 从一条举报填出表单的七个字段（单元测试用）。
    public static func formState(from report: WeizhangReport) -> ReportForm {
        ReportForm(
            illegalTime: report.illegalTime, carNum: report.carNum, carType: report.carType,
            reportType: report.reportType, illegalAddr: report.illegalAddr, locateAddr: report.locateAddr,
            description: report.description)
    }

    private func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
