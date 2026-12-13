import Foundation
import OneBoxCore
import OneBoxDesign

@testable import ToolWeizhang

// 新建举报表单的测试用具：假的定位、假的保存、装好的表单。任何测试都不会向真实的上游或云服务发请求，也不会提交真实的举报。

/// samplePlace 是一个位置的两套坐标和地址，都是假的。
func samplePlace(address: String = "广东省深圳市福田区深南大道 靠近益田路约 30 米", addressError: String? = nil) -> WeizhangPlace {
    WeizhangPlace(
        wgs84: WeizhangLatLng(lat: 22.5431, lng: 114.0579), gcj02: WeizhangLatLng(lat: 22.5402, lng: 114.0637),
        address: address, addressError: addressError)
}

/// shotFrame 是一张截图：内容随时刻变，才分得出提交时的先后顺序。
func shotFrame(_ time: Double) -> CapturedFrame {
    CapturedFrame(jpeg: Data("shot-\(time)".utf8), time: time, width: 3840, height: 2160)
}

/// plateResult 是一次车牌识别的回答。
func plateResult(_ plate: String = "粤BD12345", type: String = "02") -> WeizhangPlateResult {
    WeizhangPlateResult(plate: plate, carType: type, text: plate)
}

/// ScriptedGeo 按剧本定位：每次调用用掉一条，只剩最后一条时一直重复它。
actor ScriptedGeo: WeizhangGeoAPI {
    enum Outcome: Sendable {
        case place(WeizhangPlace)
        case failure(any Error)
        /// gated 要等门开了才给答案。门口的等待不响应取消：模拟「请求已发出、答复迟到」。
        case gated(Latch, WeizhangPlace)
    }

    private var outcomes: [Outcome]
    private(set) var calls: [(point: WeizhangLatLng, system: WeizhangCoordinateSystem)] = []

    init(_ outcomes: [Outcome] = [.place(samplePlace())]) { self.outcomes = outcomes }

    func script(_ outcomes: [Outcome]) { self.outcomes = outcomes }

    func locate(_ point: WeizhangLatLng, from system: WeizhangCoordinateSystem) async throws -> WeizhangPlace {
        calls.append((point, system))
        let outcome = outcomes.count > 1 ? outcomes.removeFirst() : outcomes[0]
        switch outcome {
        case .place(let place): return place
        case .failure(let error): throw error
        case .gated(let latch, let place):
            await latch.wait()
            return place
        }
    }
}

/// ScriptedWriter 按剧本保存举报，规则同 `ScriptedGeo`。
actor ScriptedWriter: WeizhangReportWriteAPI {
    enum Outcome: Sendable {
        case report(WeizhangReport)
        case failure(any Error)
        case gated(Latch, WeizhangReport)
    }

    private var outcomes: [Outcome]
    /// created 是送来保存的每一份：详情与按顺序排好的截图。
    private(set) var created: [(meta: WeizhangReportMeta, shots: [Data])] = []

    init(_ outcomes: [Outcome] = [.report(sampleReport(id: 7))]) { self.outcomes = outcomes }

    func script(_ outcomes: [Outcome]) { self.outcomes = outcomes }

    func createReport(_ meta: WeizhangReportMeta, shots: [Data]) async throws -> WeizhangReport {
        created.append((meta, shots))
        let outcome = outcomes.count > 1 ? outcomes.removeFirst() : outcomes[0]
        switch outcome {
        case .report(let report): return report
        case .failure(let error): throw error
        case .gated(let latch, let report):
            await latch.wait()
            return report
        }
    }
}

/// MetaBox 让测试在表单已经建好之后改服务器给的启动信息。
@MainActor
final class MetaBox {
    var value: WeizhangMeta

    init(_ value: WeizhangMeta) { self.value = value }
}

/// EditorRig 把一个 `ReportEditorModel` 与它背后的视频接收（`IntakeRig`）、假定位、假保存装在一起。
@MainActor
final class EditorRig {
    let intakeRig: IntakeRig
    let geo: ScriptedGeo
    let writer: ScriptedWriter
    let model: ReportEditorModel
    let box: MetaBox
    /// saved 是保存成功后通知过页面的举报。
    private(set) var saved: [WeizhangReport] = []

    var intake: VideoIntakeModel { intakeRig.model }
    var toasts: ToastCenter { intakeRig.toasts }
    var grabber: ScriptedGrabber { intakeRig.grabber }
    var recognizer: ScriptedRecognizer { intakeRig.recognizer }
    var server: FakeUploadServer { intakeRig.server }

    /// init 默认的首帧读到了时间和 GPS（和 Web 测试里的一样），定位总是成功。
    init(
        geo: ScriptedGeo = ScriptedGeo(), writer: ScriptedWriter = ScriptedWriter(),
        server: FakeUploadServer = FakeUploadServer(size: 1000, chunkSize: 100),
        grabber: ScriptedGrabber = ScriptedGrabber(),
        recognizer: ScriptedRecognizer = ScriptedRecognizer([
            .result(
                sampleFrameResult(time: "2026-11-20 10:00:00", lat: 22.5431, lng: 114.0579, timeText: "", gpsText: ""))
        ]), meta: WeizhangMeta = sampleMeta()
    ) {
        let rig = IntakeRig(server: server, grabber: grabber, recognizer: recognizer)
        let box = MetaBox(meta)
        intakeRig = rig
        self.geo = geo
        self.writer = writer
        self.box = box
        model = ReportEditorModel(
            intake: rig.model, geoAPI: geo, plateAPI: recognizer, writeAPI: writer, grabber: grabber,
            toasts: rig.toasts, meta: { box.value })
        model.onSaved = { [weak self] in self?.saved.append($0) }
    }

    /// chooseAndSettle 选一段视频，等上传、识别与识别带来的那次定位都收场。
    @discardableResult
    func chooseAndSettle(size: Int = 1000) async throws -> PickedVideo {
        let video = try await intakeRig.chooseAndSettle(size: size)
        await model.waitForLocate()
        return video
    }

    /// fillIn 选好视频并把表单填到可以保存的样子：车牌带着空格与小写字母、地址带着空格，提交时车牌要整理成大写、地址要修剪。
    func fillIn() async throws {
        try await chooseAndSettle()
        fillRest()
    }

    /// fillRest 填视频之外的部分：起止点、车牌、地址、描述和三张截图。
    func fillRest() {
        model.setDuration(60)
        model.clip.start = 12.345
        model.clip.end = 30
        model.form.carNum = " 粤bd12345 "
        model.form.illegalAddr = " 深南大道与益田路交叉口 "
        model.form.description = "连续变道未打灯"
        model.addShot(shotFrame(14))
        model.addShot(shotFrame(18.5))
        model.addShot(shotFrame(22.25))
    }
}
