import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 真实的 `LiveWeizhangAPI` 走桩网络：证明路径、方法、请求体都和后端对得上。任何测试都不连真实的服务器。
struct WeizhangAPITests {
    private func reportBody(id: Int = 1, status: String = "scheduled") -> JSONValue {
        .object([
            "id": .number(Double(id)), "status": .string(status), "car_num": .string("粤B11111"),
            "car_type": .string("01"), "car_type_label": .string("蓝牌"), "report_type": .number(8),
            "report_type_label": .string("变道不打灯"), "illegal_addr": .string("示例路"),
            "locate_addr": .string("示例路附近"), "description": .string(""),
            "illegal_time": .string("2026-12-07 08:15:30"), "lat": .number(22.5), "lng": .number(114),
            "clip_start": .number(0), "clip_end": .number(1), "video_name": .string("v.mp4"),
            "video_size": .number(3), "submit_at": .string("2026-12-09T02:00:00Z"), "attempts": .number(0),
            "last_error": .string(""), "created_at": .string("2026-12-07T10:00:00Z"), "shots": .array([]),
        ])
    }

    @Test("读启动信息走 GET /api/weizhang/meta")
    func readsMeta() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/weizhang/meta",
            .ok(
                .object([
                    "report_types": .array([.object(["value": .number(8), "label": .string("变道不打灯")])]),
                    "car_types": .array([.object(["code": .string("01"), "label": .string("蓝牌")])]),
                    "default_report_type": .number(8), "shot_count": .number(3), "chunk_size": .number(8_388_608),
                    "max_video_bytes": .number(2_147_483_648), "max_clip_bytes": .number(157_286_400),
                    "map_ready": .bool(true), "profile_missing": .array([.string("token")]),
                    "records_ready": .bool(false),
                ])))
        let meta = try await LiveWeizhangAPI(client: h.api).meta()
        #expect(meta.defaultReportType == 8)
        #expect(meta.profileMissing == ["token"])
        #expect(h.transport.requests("GET", "/api/weizhang/meta").count == 1)
    }

    @Test("读资料走 GET /api/weizhang/profile")
    func readsProfile() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/weizhang/profile",
            .ok(
                .object([
                    "fields": .array([
                        .object([
                            "key": .string("name"), "label": .string("姓名"), "value": .string("示例举报人"),
                            "optional": .bool(false),
                        ])
                    ])
                ])))
        let view = try await LiveWeizhangAPI(client: h.api).profile()
        #expect(view.fields.map(\.key) == ["name"])
    }

    @Test("存资料走 PUT /api/weizhang/profile，请求体只带改过的：set 与 clear")
    func savesProfile() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/weizhang/profile", .ok(.object(["fields": .array([])])))
        _ = try await LiveWeizhangAPI(client: h.api).saveProfile(
            WeizhangProfileChange(set: ["name": "新名字"], clear: ["token"]))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.header("Content-Type") == "application/json")
        let json = try JSONSerialization.jsonObject(with: #require(sent.body))
        let body = try #require(json as? [String: Any])
        #expect((body["set"] as? [String: String]) == ["name": "新名字"])
        #expect((body["clear"] as? [String]) == ["token"])
    }

    @Test("存资料被服务器拒绝时抛它的原话（比如「姓名 不正确」）")
    func saveProfileRefusal() async {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/weizhang/profile", .apiFailure(status: 400, message: "姓名 不正确"))
        do {
            _ = try await LiveWeizhangAPI(client: h.api).saveProfile(WeizhangProfileChange(set: ["name": "x"]))
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 400)
            #expect(error.message == "姓名 不正确")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("读常用地址走 GET /api/weizhang/presets；Go 的空列表是 null，读成空数组")
    func readsPresets() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/weizhang/presets",
            .ok(.array([.object(["id": .number(2), "address": .string("示例路")])])))
        #expect(try await LiveWeizhangAPI(client: h.api).presets() == [WeizhangPreset(id: 2, address: "示例路")])

        let empty = APIHarness()
        empty.transport.stub("GET", "/api/weizhang/presets", .ok(.null))
        #expect(try await LiveWeizhangAPI(client: empty.api).presets().isEmpty)
    }

    @Test("新增、修改、删除常用地址的路径与请求体")
    func writesPresets() async throws {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/weizhang/presets", .ok(.object(["id": .number(3), "address": .string("新增")])))
        h.transport.stub(
            "PUT", "/api/weizhang/presets/3", .ok(.object(["id": .number(3), "address": .string("改后")])))
        h.transport.stub("DELETE", "/api/weizhang/presets/3", .ok(.null))
        let api = LiveWeizhangAPI(client: h.api)

        #expect(try await api.addPreset(address: "新增") == WeizhangPreset(id: 3, address: "新增"))
        let added = try #require(h.transport.requests("POST", "/api/weizhang/presets").first)
        #expect(added.bodyText == #"{"address":"新增"}"#)

        #expect(try await api.updatePreset(id: 3, address: "改后") == WeizhangPreset(id: 3, address: "改后"))
        let updated = try #require(h.transport.requests("PUT", "/api/weizhang/presets/3").first)
        #expect(updated.bodyText == #"{"address":"改后"}"#)

        try await api.removePreset(id: 3)
        #expect(h.transport.requests("DELETE", "/api/weizhang/presets/3").count == 1)
    }

    @Test("同样的地址已经有了：409 与服务器的原话")
    func duplicatePreset() async {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/weizhang/presets", .apiFailure(status: 409, message: "已经有同样的预设地址了"))
        do {
            _ = try await LiveWeizhangAPI(client: h.api).addPreset(address: "示例路")
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 409)
            #expect(error.message == "已经有同样的预设地址了")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("读待提交的举报走 GET /api/weizhang/reports；null 读成空数组")
    func readsReports() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/weizhang/reports", .ok(.array([reportBody(id: 7, status: "failed")])))
        let list = try await LiveWeizhangAPI(client: h.api).reports()
        #expect(list.map(\.id) == [7])
        #expect(list.first?.status == .failed)

        let empty = APIHarness()
        empty.transport.stub("GET", "/api/weizhang/reports", .ok(.null))
        #expect(try await LiveWeizhangAPI(client: empty.api).reports().isEmpty)
    }

    @Test("立即举报走 POST /api/weizhang/reports/:id/submit，没有请求体，回的是服务器接手之后的这一条")
    func submitsAReport() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/weizhang/reports/7/submit", .ok(reportBody(id: 7, status: "submitting")))
        let answered = try await LiveWeizhangAPI(client: h.api).submitReport(id: 7)
        #expect(answered.id == 7)
        #expect(answered.status == .submitting)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/weizhang/reports/7/submit")
        #expect(sent.body == nil)
    }

    @Test("服务器不收这次立即举报：抛出它的原话")
    func submitRefusal() async {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/weizhang/reports/7/submit", .apiFailure(status: 409, message: "这条举报已经提交过了"))
        do {
            _ = try await LiveWeizhangAPI(client: h.api).submitReport(id: 7)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 409)
            #expect(error.message == "这条举报已经提交过了")
        } catch {
            Issue.record("不该是别的错误：\(error)")
        }
    }

    @Test("删除一条举报走 DELETE /api/weizhang/reports/:id；正在提交的删不掉，是 409 与服务器的原话")
    func removesAReport() async throws {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/weizhang/reports/7", .ok())
        try await LiveWeizhangAPI(client: h.api).removeReport(id: 7)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "DELETE")
        #expect(sent.path == "/api/weizhang/reports/7")

        let busy = APIHarness()
        busy.transport.stub(
            "DELETE", "/api/weizhang/reports/8", .apiFailure(status: 409, message: "这条举报正在提交，等提交完成后再删除"))
        do {
            try await LiveWeizhangAPI(client: busy.api).removeReport(id: 8)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.message == "这条举报正在提交，等提交完成后再删除")
        } catch {
            Issue.record("不该是别的错误：\(error)")
        }
    }

    @Test("改举报走 PUT /api/weizhang/reports/:id，请求体是 JSON")
    func updatesReport() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/weizhang/reports/3", .ok(reportBody(id: 3)))
        let body = WeizhangReportUpdate(
            carNum: "粤B55555", carType: "01", reportType: 8, illegalAddr: "示例路", locateAddr: "附近",
            description: "补充", illegalTime: "2026-12-07 08:15:30", lat: 22.5431, lng: 114.0579)
        _ = try await LiveWeizhangAPI(client: h.api).updateReport(id: 3, body)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.path == "/api/weizhang/reports/3")
        #expect(sent.header("Content-Type") == "application/json")
        let json = try JSONSerialization.jsonObject(with: #require(sent.body)) as? [String: Any]
        #expect(json?["car_num"] as? String == "粤B55555")
    }

    @Test("取已截取的视频走 GET /api/weizhang/reports/:id/video：带登录凭据，要原样的字节，时限放宽到 5 分钟")
    func downloadsTheClip() async throws {
        let h = APIHarness(gateToken: "fixture-gate-token", sessionToken: "fixture-session-token")
        let clip = Data([0, 0, 0, 24, 102, 116, 121, 112])
        h.transport.stub("GET", "/api/weizhang/reports/9/video", .bytes(clip, contentType: "video/mp4"))
        let data = try await LiveWeizhangAPI(client: h.api).reportVideo(id: 9)
        #expect(data == clip)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/weizhang/reports/9/video")
        #expect(sent.header("X-Gate-Token") == "fixture-gate-token")
        #expect(sent.header("Authorization") == "Bearer fixture-session-token")
        #expect(sent.urlRequest.timeoutInterval == 300)
    }

    @Test("取视频失败：抛服务器信封里的话")
    func downloadFailure() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/weizhang/reports/9/video", .apiFailure(status: 404, message: "接口不存在"))
        do {
            _ = try await LiveWeizhangAPI(client: h.api).reportVideo(id: 9)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 404)
        } catch {
            Issue.record("不该是别的错误：\(error)")
        }
    }
}
