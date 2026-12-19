import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// ReportForm 是「举报信息」里的七个字段，初始值见 `ReportEditorModel.blankForm`。
public struct ReportForm: Equatable, Sendable {
    public var illegalTime = ""
    public var carNum = ReportEditorModel.defaultPlate
    public var carType = ""
    public var reportType = 0
    public var illegalAddr = ""
    public var locateAddr = ReportEditorModel.defaultLocateAddress
    public var description = ""
}

/// ReportClip 是要从原视频里截出来的一段：起点与终点（秒）。
public struct ReportClip: Equatable, Sendable {
    public var start = 0.0
    public var end = 0.0
}

/// ReportShot 是用户截下的一张违章画面：JPEG、它在视频里的时刻与原始分辨率。
public struct ReportShot: Identifiable, Equatable, Sendable {
    public let id: Int
    public let jpeg: Data
    public let time: Double
    public let width: Int
    public let height: Int
}

/// ReportEditorModel 是「新建举报」的表单，逻辑对应 Web `useReportEditor` 里选视频之后的那一半：
/// 违法位置、起止点与截图、车牌识别、校验与保存。选视频、上传与首帧识别归 `VideoIntakeModel`，两者靠它的两个钩子接在一起：
/// 识别出时间与位置就填进表单，视频丢掉了（换视频、放弃、保存之后）表单就回到初始状态。
@MainActor @Observable
public final class ReportEditorModel {
    /// ErrorKey 是校验错误属于哪一项。声明的顺序就是「还有几项没有完成」里的顺序。
    public enum ErrorKey: Int, CaseIterable, Sendable {
        case video, illegalTime, clip, shots, carNum, illegalAddr, description
    }

    /// PlateNote 是粘贴车牌图识别的进展；没有识别过时 `message` 为空。
    public struct PlateNote: Equatable, Sendable {
        public var phase = VideoIntakeModel.Phase.idle
        public var message = ""
    }

    /// defaultPlate 是车牌输入框的默认开头：只剩这个前缀表示还没填完，保存时按必填拒绝。
    public nonisolated static let defaultPlate = "粤B"
    /// defaultLocateAddress 是定位地址的初始值：举报都发生在深圳，所以写死，用户按需修改。它和地图上点选的位置没有联动。
    public nonisolated static let defaultLocateAddress = "广东省深圳市"
    /// maxDescriptionCharacters 与上游一致；maxAddressCharacters 与 Web 输入框的 `maxlength` 一致。
    public nonisolated static let maxDescriptionCharacters = 100
    public nonisolated static let maxAddressCharacters = 200

    public var form: ReportForm
    public var clip = ReportClip()
    /// duration 是播放器读到的视频长度（秒）；没读到时为 0。
    public private(set) var duration = 0.0
    public private(set) var place: WeizhangPlace?
    /// locating 为真时正在查点中位置的坐标与地址。
    public private(set) var locating = false
    public private(set) var shots: [ReportShot] = []
    /// capturing 为真时正在取一帧：取完之前再点「截取」没有用，免得一次点出两张。
    public private(set) var capturing = false
    /// plateResult 是粘贴的车牌图读到的内容，摆在放大的截图旁边让用户对着画面核对；没读到或识别失败时是 nil。
    public private(set) var plateResult: WeizhangPlateResult?
    public private(set) var plateNote = PlateNote()
    /// saving 为真时字段都锁住，免得改到一半的内容和提交出去的对不上。
    public private(set) var saving = false
    /// attempted 在用户点过一次「保存」之后为真：没填完之前就满屏红字，是在吓唬人。
    public private(set) var attempted = false

    /// onSaved 在举报保存好之后调用：页面据此把它放进「待提交」的列表。
    @ObservationIgnored public var onSaved: (@MainActor (WeizhangReport) -> Void)?

    public let intake: VideoIntakeModel
    private let geoAPI: any WeizhangGeoAPI
    private let plateAPI: any WeizhangRecognizeAPI
    private let writeAPI: any WeizhangReportWriteAPI
    private let grabber: any FrameGrabbing
    private let toasts: ToastCenter
    private let meta: @MainActor () -> WeizhangMeta?
    private let locateGate = LatestGate()
    private let plateGate = LatestGate()
    @ObservationIgnored private var locateTask: Task<Void, Never>?
    private var nextShotID = 1

    public init(
        intake: VideoIntakeModel, geoAPI: any WeizhangGeoAPI, plateAPI: any WeizhangRecognizeAPI,
        writeAPI: any WeizhangReportWriteAPI, grabber: any FrameGrabbing = AVFrameGrabber(), toasts: ToastCenter,
        meta: @escaping @MainActor () -> WeizhangMeta?
    ) {
        self.intake = intake
        self.geoAPI = geoAPI
        self.plateAPI = plateAPI
        self.writeAPI = writeAPI
        self.grabber = grabber
        self.toasts = toasts
        self.meta = meta
        form = Self.blankForm(meta: meta())
        intake.onRecognized = { [weak self] in self?.recognized($0) }
        intake.onDiscard = { [weak self] in self?.reset() }
    }

    isolated deinit {
        locateTask?.cancel()
    }

    /// blankForm 是没填任何东西的表单：车牌类型取列表里的第一项，违法类型取服务器给的默认值。
    static func blankForm(meta: WeizhangMeta?) -> ReportForm {
        var form = ReportForm()
        form.carType = meta?.carTypes.first?.code ?? ""
        form.reportType = meta?.defaultReportType ?? 0
        return form
    }

    /// shotCount 是需要截几张。
    public var shotCount: Int { meta()?.shotCount ?? 0 }

    // MARK: 位置

    /// pick 是用户在地图上点了一个位置（火星坐标）。
    public func pick(_ point: WeizhangLatLng) async {
        await locate(point, from: .gcj02)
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

    /// recognized 在首帧识别出结果之后调用：读到的时间填进违法时间，读到的位置（行车记录仪给的 WGS-84）去查地址。
    private func recognized(_ result: WeizhangFrameResult) {
        if !result.time.isEmpty { form.illegalTime = result.time }
        guard result.hasGPS else { return }
        let point = WeizhangLatLng(lat: result.lat, lng: result.lng)
        locateTask = Task { [weak self] in
            await self?.locate(point, from: .wgs84)
        }
    }

    /// waitForLocate 等识别带来的那次定位落地，测试用。
    func waitForLocate() async { await locateTask?.value }

    // MARK: 播放器里的操作

    /// setDuration 记下播放器读到的视频长度：结束点默认在视频的末尾，用户另选过结束点（没超出视频）就不动它。
    public func setDuration(_ seconds: Double) {
        duration = seconds
        if clip.end == 0 || clip.end > seconds { clip.end = Self.round2(seconds) }
    }

    /// addShot 记下一张截图；已经够数了就不收，回 false。
    @discardableResult
    public func addShot(_ frame: CapturedFrame) -> Bool {
        guard shots.count < shotCount else { return false }
        shots.append(
            ReportShot(id: nextShotID, jpeg: frame.jpeg, time: frame.time, width: frame.width, height: frame.height))
        nextShotID += 1
        return true
    }

    public func removeShot(id: Int) {
        shots.removeAll { $0.id == id }
    }

    /// recognizeCurrent 取视频在 `time` 秒的那一帧交给服务器重新识别时间和位置；还在识别时点了没有用。
    public func recognizeCurrent(at time: Double) async {
        guard let video = intake.video, intake.recognition.phase != .working else { return }
        do {
            let frame = try await grabber.frame(of: video.url, at: time)
            // 取帧期间视频被换掉或放弃了：这一帧不属于现在这份举报。
            guard intake.video == video else { return }
            intake.recognizeFrame(jpeg: frame.jpeg)
        } catch is CancellationError {
            return
        } catch {
            toasts.error(weizhangUserMessage(error, fallback: WeizhangMessages.captureFailed))
        }
    }

    /// capture 截下视频在 `time` 秒的那一帧：失败时说明原因，已有的截图不受影响。
    public func capture(at time: Double) async {
        guard !capturing, let video = intake.video, shots.count < shotCount else { return }
        capturing = true
        defer { capturing = false }
        do {
            let frame = try await grabber.frame(of: video.url, at: time)
            // 取帧期间视频被换掉或放弃了：这一帧不属于现在这份举报。
            guard intake.video == video else { return }
            addShot(frame)
        } catch is CancellationError {
            return
        } catch {
            toasts.error(weizhangUserMessage(error, fallback: WeizhangMessages.captureFailed))
        }
    }

    // MARK: 车牌（粘贴或选一张图识别）

    /// recognizePlate 把一张车牌图交给服务器识别：读到了就填车牌，类型也读到了（并且是服务器认得的类型）就一并改掉。
    public func recognizePlate(image: Data, contentType: String) async {
        let ticket = plateGate.begin()
        plateNote = PlateNote(phase: .working, message: WeizhangMessages.plateRecognizing)
        plateResult = nil
        do {
            let result = try await plateAPI.recognizePlate(image: image, contentType: contentType)
            guard plateGate.isCurrent(ticket) else { return }
            guard !result.plate.isEmpty else {
                plateNote = PlateNote(phase: .failed, message: WeizhangMessages.plateNotFound)
                return
            }
            plateResult = result
            form.carNum = result.plate
            if meta()?.carTypes.contains(where: { $0.code == result.carType }) == true { form.carType = result.carType }
            // 成功不再单独提示：车牌框里已经是识别出的车牌，识别结果由放大的截图旁边展示。
            plateNote = PlateNote(phase: .done, message: "")
        } catch {
            guard plateGate.isCurrent(ticket), !(error is CancellationError) else { return }
            plateNote = PlateNote(
                phase: .failed, message: weizhangUserMessage(error, fallback: WeizhangMessages.recognitionFailed))
        }
    }

    // MARK: 校验

    /// errors 是现在填的内容有哪些问题，每一项一句话；全部合格时是空的。
    public var errors: [ErrorKey: String] {
        var found: [ErrorKey: String] = [:]
        if intake.video == nil { found[.video] = WeizhangMessages.errorVideo }
        let time = form.illegalTime.trimmingCharacters(in: .whitespacesAndNewlines)
        if time.isEmpty {
            found[.illegalTime] = WeizhangMessages.errorIllegalTime
        } else if !WeizhangFormat.isIllegalTime(time) {
            found[.illegalTime] = WeizhangMessages.errorIllegalTimeFormat
        }
        if !(clip.end > clip.start) { found[.clip] = WeizhangMessages.errorClip }
        if shots.count != shotCount {
            found[.shots] = WeizhangMessages.errorShots(need: shotCount, have: shots.count)
        }
        if PlateValidation.validate(form.carNum) == nil { found[.carNum] = WeizhangMessages.errorCarNum }
        if Self.trimmed(form.illegalAddr).isEmpty { found[.illegalAddr] = WeizhangMessages.errorIllegalAddr }
        if Self.runeCount(Self.trimmed(form.description)) > Self.maxDescriptionCharacters {
            found[.description] = WeizhangMessages.errorDescription(max: Self.maxDescriptionCharacters)
        }
        return found
    }

    /// visibleErrors 只在用户点过一次「保存」之后才有内容。
    public var visibleErrors: [ErrorKey: String] { attempted ? errors : [:] }

    /// problems 是「还有几项没有完成」列出的话：保存不了的原因全部列在保存按钮旁（视频、位置、起止点、截图这几项没有自己的输入框）。
    public var problems: [String] {
        let shown = visibleErrors
        return ErrorKey.allCases.compactMap { shown[$0] }
    }

    /// clipEstimateBytes 按目前截取的区间，估算截出来的视频有多大（按平均码率，实际会有出入）；还不知道时为 0。
    public var clipEstimateBytes: Int64 {
        guard let video = intake.video, duration > 0, clip.end > clip.start else { return 0 }
        return Int64((Double(video.size) * (clip.end - clip.start) / duration + 0.5).rounded(.down))
    }

    /// uploadReady 为真：视频已经完整地传到了服务器，保存才有东西可用。
    public var uploadReady: Bool { intake.upload.phase == .done }

    /// saveHint 是保存按钮旁的提示：视频还没传好时说为什么保存不了；传好了或没选视频就是空串。
    public var saveHint: String {
        switch intake.upload.phase {
        case .working: WeizhangMessages.saveHintUploading(percent: intake.upload.percent)
        case .failed: WeizhangMessages.saveHintUploadFailed
        case .idle, .done: ""
        }
    }

    // MARK: 保存

    /// save 保存举报：校验不过、视频还没传完或失败时回 nil（失败的原因已经提示过），成功后编辑区回到初始状态。
    @discardableResult
    public func save() async -> WeizhangReport? {
        attempted = true
        guard !saving, uploadReady, errors.isEmpty, let meta = buildMeta() else { return nil }
        saving = true
        defer { saving = false }
        do {
            let report = try await writeAPI.createReport(meta, shots: shots.map(\.jpeg))
            // 服务器已经用掉了这次上传：只丢本地的，不请服务器删。
            intake.discard()
            toasts.success(WeizhangMessages.savedSchedule(Format.dateTime(report.submitAt)))
            onSaved?(report)
            return report
        } catch {
            toasts.error(describeError(error))
            return nil
        }
    }

    private func buildMeta() -> WeizhangReportMeta? {
        guard let carNum = PlateValidation.validate(form.carNum) else { return nil }
        // 位置是选填的：没定位置时两套坐标都按 0 提交。
        return WeizhangReportMeta(
            uploadID: intake.upload.sessionID, clipStart: Self.round2(clip.start), clipEnd: Self.round2(clip.end),
            carNum: carNum, carType: form.carType, reportType: form.reportType,
            illegalAddr: Self.trimmed(form.illegalAddr), locateAddr: Self.trimmed(form.locateAddr),
            description: Self.trimmed(form.description), illegalTime: Self.trimmed(form.illegalTime),
            // 提交与照片的 EXIF 都用 WGS-84（行车记录仪和手机给的就是它）。
            lat: place?.wgs84.lat ?? 0, lng: place?.wgs84.lng ?? 0, shotTimes: shots.map { Self.round2($0.time) })
    }

    // MARK: 清理

    /// reset 丢掉这份举报填过的一切，回到没选视频的样子：视频被换掉、放弃或保存之后由 `VideoIntakeModel` 调用。
    private func reset() {
        locateGate.invalidate()
        plateGate.invalidate()
        locateTask?.cancel()
        locateTask = nil
        form = Self.blankForm(meta: meta())
        place = nil
        locating = false
        plateResult = nil
        plateNote = PlateNote()
        clip = ReportClip()
        duration = 0
        shots = []
        attempted = false
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// runeCount 按字符（Unicode 码点）数字数：一个表情算一个，和上游以及 Web 的口径一致。
    public static func runeCount(_ text: String) -> Int {
        text.unicodeScalars.count
    }

    /// round2 取到两位小数；与 JavaScript 的 `Math.round` 一样，正好在中间的数往大的一边取。
    static func round2(_ value: Double) -> Double {
        ((value * 100) + 0.5).rounded(.down) / 100
    }
}
