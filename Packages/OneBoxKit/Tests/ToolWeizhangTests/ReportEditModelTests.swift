import Foundation
import OneBoxCore
import OneBoxDesign
import Testing

@testable import ToolWeizhang

@MainActor
struct ReportEditModelTests {
    private final class StubGeo: WeizhangGeoAPI, @unchecked Sendable {
        let place: WeizhangPlace
        private(set) var calls = 0
        init(place: WeizhangPlace) { self.place = place }
        func locate(_ point: WeizhangLatLng, from system: WeizhangCoordinateSystem) async throws -> WeizhangPlace {
            calls += 1
            return place
        }
    }

    private func samplePlace() -> WeizhangPlace {
        WeizhangPlace(
            wgs84: WeizhangLatLng(lat: 22.5431, lng: 114.0579), gcj02: WeizhangLatLng(lat: 22.5402, lng: 114.0637),
            address: "示例路附近")
    }

    @Test("保存成功提示并回调 onSaved")
    func submitSuccess() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 3)])]
        let toasts = ToastCenter()
        let model = ReportEditModel(
            report: sampleReport(id: 3), geoAPI: StubGeo(place: samplePlace()), reportsAPI: api, toasts: toasts)
        await model.waitForBootstrap()
        model.form.carNum = "粤B55555"
        var saved: WeizhangReport?
        model.onSaved = { saved = $0 }
        let ok = await model.submit()
        #expect(ok)
        #expect(saved?.carNum == "粤B55555")
        #expect(toastMessages(toasts, .success) == [WeizhangMessages.savedChanges])
    }

    @Test("没有位置的举报不去查定位，保存时位置按 0 提交")
    func savesAReportWithoutAPosition() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 3)])]
        let geo = StubGeo(place: samplePlace())
        let model = ReportEditModel(
            report: sampleReport(
                id: 3, lat: 0, lng: 0), geoAPI: geo, reportsAPI: api, toasts: ToastCenter())
        await model.waitForBootstrap()
        #expect(geo.calls == 0)
        #expect(model.place == nil)

        let ok = await model.submit()

        #expect(ok)
        let sent = api.updateBodies.last
        #expect(sent?.lat == 0)
        #expect(sent?.lng == 0)
    }

    @Test("保存失败把服务器的原话写在表单里")
    func submitFailure() async {
        let api = ScriptedWeizhangAPI()
        api.updateReportResult = .failure(ApiError(status: 409, message: "这条举报正在提交，等提交完成后再修改"))
        let model = ReportEditModel(
            report: sampleReport(id: 3), geoAPI: StubGeo(place: samplePlace()), reportsAPI: api, toasts: ToastCenter())
        await model.waitForBootstrap()
        let ok = await model.submit()
        #expect(!ok)
        #expect(model.failure == "这条举报正在提交，等提交完成后再修改")
    }
}
