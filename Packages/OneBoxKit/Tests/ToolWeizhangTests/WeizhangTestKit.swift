import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// weizhangContext 造一份工具上下文；`api` 默认是没有任何桩的接口，用到了会得到一个明确的失败。
@MainActor
func weizhangContext(api: APIClient = APIHarness().api, toasts: ToastCenter = ToastCenter()) -> ToolContext {
    ToolContext(
        api: api,
        identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
        server: ServerInfo(address: ServerAddress("https://box.example.test")!),
        tools: [], toasts: toasts)
}

/// toastMessages 取出某一类提示的全部文字。
@MainActor
func toastMessages(_ toasts: ToastCenter, _ kind: ToastCenter.Kind) -> [String] {
    toasts.toasts.filter { $0.kind == kind }.map(\.message)
}

let networkDown = ApiError(status: 0, message: "网络连接失败，请检查网络后重试")
let gateRefusal = ApiError(status: 401, message: "请先登录")

// MARK: 样例数据（明显是假的；默认值与 `Fixtures/weizhang/` 里的夹具同一份）

func sampleMeta(missing: [String] = [], recordsReady: Bool = true) -> WeizhangMeta {
    WeizhangMeta(
        reportTypes: [
            WeizhangReportType(value: 2, label: "占公交车道"), WeizhangReportType(value: 8, label: "变道不打灯"),
            WeizhangReportType(value: 99, label: "其他"),
        ],
        carTypes: [WeizhangCarType(code: "01", label: "蓝牌"), WeizhangCarType(code: "02", label: "黄牌")],
        defaultReportType: 8, shotCount: 3, chunkSize: 8_388_608, maxVideoBytes: 2_147_483_648,
        maxClipBytes: 157_286_400, mapReady: true, profileMissing: missing, recordsReady: recordsReady)
}

func sampleField(_ key: String, label: String? = nil, value: String = "", optional: Bool = false)
    -> WeizhangProfileField
{
    WeizhangProfileField(key: key, label: label ?? key, value: value, optional: optional)
}

/// sampleFields 是资料的全部九项（七项必填、两项选填）；`filled` 里有的键给一个值，其余留空。
func sampleFields(filled: [String: String] = [:]) -> [WeizhangProfileField] {
    let required = ["name", "mobile", "id_card", "token", "wechat_unionid", "wechat_mini_openid", "wechat_openid"]
    let optional = ["query_id_card", "query_token"]
    return required.map { sampleField($0, label: "标签-\($0)", value: filled[$0] ?? "") }
        + optional.map { sampleField($0, label: "标签-\($0)", value: filled[$0] ?? "", optional: true) }
}

/// fullProfile 是每个必填项都填了的资料。
let fullProfile: [String: String] = [
    "name": "示例举报人", "mobile": "13800000000", "id_card": "123456789012345678", "token": "FixtureToken_not_real",
    "wechat_unionid": "fixture-unionid", "wechat_mini_openid": "fixture-mini-openid",
    "wechat_openid": "fixture-openid",
]

func samplePreset(_ id: Int, _ address: String = "") -> WeizhangPreset {
    WeizhangPreset(id: id, address: address.isEmpty ? "示例地址 \(id)" : address)
}

func sampleReport(
    id: Int = 1, status: WeizhangReportStatus = .scheduled, carNum: String = "粤B11111",
    submitAt: String = "2026-12-09T02:00:00Z", nextTryAt: String? = nil, attempts: Int = 0, lastError: String = "",
    lat: Double = 22.5431, lng: Double = 114.0579
) -> WeizhangReport {
    WeizhangReport(
        id: id, status: status, carNum: carNum, carType: "01", carTypeLabel: "蓝牌", reportType: 8,
        reportTypeLabel: "变道不打灯", illegalAddr: "示例大道与示例路交叉口", locateAddr: "示例大道与示例路交叉口附近",
        description: "", illegalTime: "2026-12-07 08:15:30", lat: lat, lng: lng, clipStart: 3.5, clipEnd: 12,
        videoName: "fixture-clip-\(id).mp4", videoSize: 23_456_789, submitAt: submitAt, nextTryAt: nextTryAt,
        attempts: attempts, lastError: lastError, createdAt: "2026-12-07T10:00:00Z", shots: [])
}

/// detailReport 是详情用的完整样例：各项都填了、带三张截图，逐项与 Web 测试里的 `makeReport` 一致（车牌换成明显是假的）。
func detailReport(
    id: Int = 1, status: WeizhangReportStatus = .scheduled, attempts: Int = 0, lastError: String = "",
    nextTryAt: String? = nil, submitAt: String = "2026-11-22T22:00:00Z", submittedAt: String? = nil,
    expiresAt: String? = nil, description: String = "变道没有打灯", locateAddr: String = "广东省深圳市福田区深南大道",
    lat: Double = 22.5431, lng: Double = 114.0579
) -> WeizhangReport {
    let megabyte: Int64 = 1_048_576
    return WeizhangReport(
        id: id, status: status, carNum: "粤B11111", carType: "02", carTypeLabel: "小型汽车号牌", reportType: 8,
        reportTypeLabel: "变道不打灯", illegalAddr: "深南大道与益田路交叉口", locateAddr: locateAddr,
        description: description, illegalTime: "2026-11-20 10:00:00", lat: lat, lng: lng, clipStart: 3,
        clipEnd: 14.5, videoName: "DRIVE0001.MP4", videoSize: 5 * megabyte, submitAt: submitAt, nextTryAt: nextTryAt,
        attempts: attempts, lastError: lastError, submittedAt: submittedAt, expiresAt: expiresAt,
        createdAt: "2026-11-20T04:30:00Z",
        shots: [
            WeizhangReportShot(seq: 1, videoTime: 4, width: 3840, height: 2160, size: megabyte),
            WeizhangReportShot(seq: 2, videoTime: 8.5, width: 3840, height: 2160, size: megabyte),
            WeizhangReportShot(seq: 3, videoTime: 12, width: 3840, height: 2160, size: megabyte),
        ])
}

// MARK: 假接口

/// ScriptedWeizhangAPI 是按剧本回答的假接口：读取与写入各自能停在半路，测试才能在「请求在途」时做别的事，
/// 验证迟到的结果不会盖掉现状、同一刻连点只发一个请求。任何测试都不会向真实的上游或云服务发请求。
@MainActor
final class ScriptedWeizhangAPI: WeizhangMetaAPI, WeizhangProfileAPI, WeizhangPresetsAPI, WeizhangReportsAPI {
    var metaResult: Result<WeizhangMeta, ApiError> = .success(sampleMeta())
    var profileResult: Result<WeizhangProfileView, ApiError> = .success(
        WeizhangProfileView(fields: sampleFields(filled: fullProfile)))
    /// saveProfileResult 为空时，保存成功并回「把改动应用到当前资料」之后的样子。
    var saveProfileResult: Result<WeizhangProfileView, ApiError>?
    var presetsResult: Result<[WeizhangPreset], ApiError> = .success([])
    var addPresetResult: Result<WeizhangPreset, ApiError>?
    var updatePresetResult: Result<WeizhangPreset, ApiError>?
    var removePresetFailure: ApiError?
    /// reportsResults 依次回答「读举报列表」，用完后一直回最后一项。回答在请求发出的那一刻就定下。
    var reportsResults: [Result<[WeizhangReport], ApiError>] = [.success([])]
    /// submitReportResult 为空时，请求立即举报成功并回「提交中」的这一条。
    var submitReportResult: Result<WeizhangReport, ApiError>?
    var removeReportFailure: ApiError?
    /// updateReportResult 为空时，保存修改成功并回「改过后的这一条」。
    var updateReportResult: Result<WeizhangReport, ApiError>?
    var holdUpdateReport = false
    private(set) var updateBodies: [WeizhangReportUpdate] = []
    private var heldUpdateReport: [CheckedContinuation<Void, Never>] = []

    var heldUpdateReportCount: Int { heldUpdateReport.count }

    /// 为真时对应的请求挂起，直到 `releaseXxx()`。
    var holdMeta = false
    var holdProfile = false
    var holdSaveProfile = false
    var holdAddPreset = false
    var holdRemovePreset = false
    var holdReports = false
    var holdSubmitReport = false
    var holdRemoveReport = false

    private(set) var metaCalls = 0
    private(set) var profileCalls = 0
    private(set) var presetsCalls = 0
    private(set) var reportsCalls = 0
    private(set) var savedChanges: [WeizhangProfileChange] = []
    private(set) var addedAddresses: [String] = []
    private(set) var updatedPresets: [WeizhangPreset] = []
    private(set) var removedIDs: [Int] = []
    private(set) var submittedReportIDs: [Int] = []
    private(set) var removedReportIDs: [Int] = []

    private var heldMeta: [CheckedContinuation<Void, Never>] = []
    private var heldProfile: [CheckedContinuation<Void, Never>] = []
    private var heldSaveProfile: [CheckedContinuation<Void, Never>] = []
    private var heldAddPreset: [CheckedContinuation<Void, Never>] = []
    private var heldRemovePreset: [CheckedContinuation<Void, Never>] = []
    private var heldReports: [CheckedContinuation<Void, Never>] = []
    private var heldSubmitReport: [CheckedContinuation<Void, Never>] = []
    private var heldRemoveReport: [CheckedContinuation<Void, Never>] = []

    var heldMetaCount: Int { heldMeta.count }
    var heldProfileCount: Int { heldProfile.count }
    var heldSaveProfileCount: Int { heldSaveProfile.count }
    var heldAddPresetCount: Int { heldAddPreset.count }
    var heldRemovePresetCount: Int { heldRemovePreset.count }
    var heldReportsCount: Int { heldReports.count }
    var heldSubmitReportCount: Int { heldSubmitReport.count }
    var heldRemoveReportCount: Int { heldRemoveReport.count }

    private func release(_ held: inout [CheckedContinuation<Void, Never>]) {
        let waiting = held
        held = []
        for continuation in waiting { continuation.resume() }
    }

    func releaseMeta() { release(&heldMeta) }
    func releaseProfile() { release(&heldProfile) }
    func releaseSaveProfile() { release(&heldSaveProfile) }
    func releaseAddPreset() { release(&heldAddPreset) }
    func releaseRemovePreset() { release(&heldRemovePreset) }
    func releaseReports() { release(&heldReports) }
    func releaseSubmitReport() { release(&heldSubmitReport) }
    func releaseRemoveReport() { release(&heldRemoveReport) }

    // MARK: 启动信息

    func meta() async throws -> WeizhangMeta {
        metaCalls += 1
        let scripted = metaResult
        if holdMeta {
            await withCheckedContinuation { heldMeta.append($0) }
            try Task.checkCancellation()
        }
        return try scripted.get()
    }

    // MARK: 资料

    func profile() async throws -> WeizhangProfileView {
        profileCalls += 1
        let scripted = profileResult
        if holdProfile {
            await withCheckedContinuation { heldProfile.append($0) }
            try Task.checkCancellation()
        }
        return try scripted.get()
    }

    func saveProfile(_ change: WeizhangProfileChange) async throws -> WeizhangProfileView {
        savedChanges.append(change)
        let scripted = saveProfileResult
        if holdSaveProfile {
            await withCheckedContinuation { heldSaveProfile.append($0) }
            try Task.checkCancellation()
        }
        if let scripted { return try scripted.get() }
        // 没有剧本：把改动应用到当前资料上回出去，和服务器的做法一样（清除的变回空串）。
        let current = try profileResult.get()
        let fields = current.fields.map { field -> WeizhangProfileField in
            if change.clear.contains(field.key) {
                return WeizhangProfileField(key: field.key, label: field.label, value: "", optional: field.optional)
            }
            if let value = change.set[field.key] {
                return WeizhangProfileField(key: field.key, label: field.label, value: value, optional: field.optional)
            }
            return field
        }
        return WeizhangProfileView(fields: fields)
    }

    // MARK: 常用地址

    func presets() async throws -> [WeizhangPreset] {
        presetsCalls += 1
        return try presetsResult.get()
    }

    func addPreset(address: String) async throws -> WeizhangPreset {
        addedAddresses.append(address)
        let scripted = addPresetResult
        if holdAddPreset {
            await withCheckedContinuation { heldAddPreset.append($0) }
            try Task.checkCancellation()
        }
        if let scripted { return try scripted.get() }
        return WeizhangPreset(id: 100 + addedAddresses.count, address: address)
    }

    func updatePreset(id: Int, address: String) async throws -> WeizhangPreset {
        let updated = WeizhangPreset(id: id, address: address)
        updatedPresets.append(updated)
        if let updatePresetResult { return try updatePresetResult.get() }
        return updated
    }

    func removePreset(id: Int) async throws {
        removedIDs.append(id)
        if holdRemovePreset {
            await withCheckedContinuation { heldRemovePreset.append($0) }
            try Task.checkCancellation()
        }
        if let removePresetFailure { throw removePresetFailure }
    }

    // MARK: 本地举报

    func reports() async throws -> [WeizhangReport] {
        let scripted = reportsResults[min(reportsCalls, reportsResults.count - 1)]
        reportsCalls += 1
        if holdReports {
            await withCheckedContinuation { heldReports.append($0) }
            try Task.checkCancellation()
        }
        return try scripted.get()
    }

    func submitReport(id: Int) async throws -> WeizhangReport {
        submittedReportIDs.append(id)
        let scripted = submitReportResult
        if holdSubmitReport {
            await withCheckedContinuation { heldSubmitReport.append($0) }
            try Task.checkCancellation()
        }
        if let scripted { return try scripted.get() }
        return sampleReport(id: id, status: .submitting)
    }

    func removeReport(id: Int) async throws {
        removedReportIDs.append(id)
        if holdRemoveReport {
            await withCheckedContinuation { heldRemoveReport.append($0) }
            try Task.checkCancellation()
        }
        if let removeReportFailure { throw removeReportFailure }
    }

    func updateReport(id: Int, _ body: WeizhangReportUpdate) async throws -> WeizhangReport {
        updateBodies.append(body)
        let scripted = updateReportResult
        if holdUpdateReport {
            await withCheckedContinuation { heldUpdateReport.append($0) }
            try Task.checkCancellation()
        }
        if let scripted { return try scripted.get() }
        let base = reportsResults.last.flatMap { try? $0.get() }?.first { $0.id == id } ?? sampleReport(id: id)
        return WeizhangReport(
            id: base.id, status: base.status, carNum: body.carNum, carType: body.carType,
            carTypeLabel: base.carTypeLabel, reportType: body.reportType, reportTypeLabel: base.reportTypeLabel,
            illegalAddr: body.illegalAddr, locateAddr: body.locateAddr, description: body.description,
            illegalTime: body.illegalTime, lat: body.lat, lng: body.lng, clipStart: base.clipStart,
            clipEnd: base.clipEnd, videoName: base.videoName, videoSize: base.videoSize, submitAt: base.submitAt,
            nextTryAt: base.nextTryAt, attempts: base.attempts, lastError: base.lastError,
            submittedAt: base.submittedAt,
            expiresAt: base.expiresAt, createdAt: base.createdAt, shots: base.shots)
    }

    func releaseUpdateReport() { release(&heldUpdateReport) }
}
