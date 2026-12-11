import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 夹具 JSON 的形状抄自后端 `weizhang` 包的 `module.go`、`profile.go`、`presets.go`、`reports.go`；
/// 这里证明每个字段都落到对应的属性上，而不是被默默丢掉。
struct WeizhangDecodingTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    private func decode<Value: Decodable>(_ type: Value.Type, _ name: String) throws -> Value {
        try Fixture.decode(Envelope<Value>.self, from: "weizhang/\(name)").data
    }

    @Test("启动信息：举报类型、车牌类型、分片与大小上限、地图与资料的状态都读到了")
    func decodeMeta() throws {
        let meta = try decode(WeizhangMeta.self, "meta-default.json")
        #expect(meta.reportTypes.count == 7)
        #expect(meta.reportTypes.first == WeizhangReportType(value: 2, label: "占公交车道"))
        #expect(meta.reportTypes.last == WeizhangReportType(value: 99, label: "其他"))
        #expect(meta.carTypes.map(\.code) == ["01", "02", "03", "04", "05", "06"])
        #expect(meta.carTypes.first?.label == "蓝牌")
        #expect(meta.defaultReportType == 8)
        #expect(meta.shotCount == 3)
        #expect(meta.chunkSize == 8_388_608)
        #expect(meta.maxVideoBytes == 2_147_483_648)
        #expect(meta.maxClipBytes == 157_286_400)
        #expect(meta.mapReady)
        #expect(meta.profileMissing.isEmpty)
        #expect(meta.recordsReady)
    }

    @Test("资料没填完时：还缺的字段名与「查不了记录」都读到了")
    func decodeMetaWithMissingProfile() throws {
        let meta = try decode(WeizhangMeta.self, "meta-profile-missing.json")
        #expect(meta.profileMissing == ["id_card", "token"])
        #expect(!meta.recordsReady)
    }

    @Test("Go 把空切片写成 null：缺了或为 null 的数组一律当空")
    func nullArraysAreEmpty() throws {
        let json = """
            {"report_types":null,"car_types":null,"default_report_type":8,"shot_count":3,"chunk_size":1,
            "max_video_bytes":2,"max_clip_bytes":3,"map_ready":false,"profile_missing":null,"records_ready":false}
            """
        let meta = try JSONDecoder().decode(WeizhangMeta.self, from: Data(json.utf8))
        #expect(meta.reportTypes.isEmpty)
        #expect(meta.carTypes.isEmpty)
        #expect(meta.profileMissing.isEmpty)
        #expect(!meta.mapReady)
    }

    @Test("举报人资料：九项按顺序读到，选填的两项带着 optional")
    func decodeProfile() throws {
        let view = try decode(WeizhangProfileView.self, "profile-default.json")
        #expect(
            view.fields.map(\.key) == [
                "name", "mobile", "id_card", "token", "wechat_unionid", "wechat_mini_openid", "wechat_openid",
                "query_id_card", "query_token",
            ])
        let name = try #require(view.fields.first)
        #expect(name == WeizhangProfileField(key: "name", label: "姓名", value: "示例举报人", optional: false))
        #expect(view.fields.filter(\.optional).map(\.key) == ["query_id_card", "query_token"])
        #expect(view.fields.last?.value == "")
    }

    @Test("资料没填全：没填的项值是空串")
    func decodeProfileWithGaps() throws {
        let view = try decode(WeizhangProfileView.self, "profile-missing.json")
        #expect(view.fields.filter { $0.value.isEmpty && !$0.optional }.map(\.key) == ["id_card", "token"])
    }

    @Test("常用违法地址：编号与地址；新增、修改的回答也是同一个形状")
    func decodePresets() throws {
        let list = try decode([WeizhangPreset].self, "presets-default.json")
        #expect(list.map(\.id) == [2, 1])
        #expect(list.first?.address == "示例大道与示例路交叉口")
        #expect(try decode(WeizhangPreset.self, "preset-created.json") == WeizhangPreset(id: 3, address: "示例新增地址"))
        #expect(try decode(WeizhangPreset.self, "preset-updated.json").id == 2)
        #expect(try decode([WeizhangPreset].self, "presets-empty.json").isEmpty)
    }

    @Test("本地举报：四种状态、重试时刻、失败原因与截图都读到了")
    func decodeReports() throws {
        let reports = try decode([WeizhangReport].self, "reports-default.json")
        #expect(reports.map(\.id) == [4, 3, 2, 1])
        #expect(reports.map(\.status) == [.submitting, .scheduled, .scheduled, .failed])

        let scheduled = try #require(reports.first { $0.id == 3 })
        #expect(scheduled.carNum == "粤B11111")
        #expect(scheduled.carType == "01")
        #expect(scheduled.carTypeLabel == "蓝牌")
        #expect(scheduled.reportType == 8)
        #expect(scheduled.reportTypeLabel == "变道不打灯")
        #expect(scheduled.illegalAddr == "示例大道与示例路交叉口")
        #expect(scheduled.locateAddr == "示例大道与示例路交叉口附近")
        #expect(scheduled.description == "81001起步、转弯、变更车道、靠边停车不按规定使用转向灯")
        #expect(scheduled.illegalTime == "2026-12-07 08:15:30")
        #expect(scheduled.lat == 22.5431)
        #expect(scheduled.lng == 114.0579)
        #expect(scheduled.clipStart == 3.5)
        #expect(scheduled.clipEnd == 12)
        #expect(scheduled.videoName == "fixture-clip-3.mp4")
        #expect(scheduled.videoSize == 23_456_789)
        #expect(scheduled.submitAt == "2026-12-09T02:00:00Z")
        #expect(scheduled.nextTryAt == nil)
        #expect(scheduled.attempts == 0)
        #expect(scheduled.lastError.isEmpty)
        #expect(scheduled.submittedAt == nil)
        #expect(scheduled.expiresAt == nil)
        #expect(scheduled.createdAt == "2026-12-07T10:00:00Z")
        #expect(scheduled.shots.count == 3)
        #expect(
            scheduled.shots.first
                == WeizhangReportShot(seq: 1, videoTime: 4.2, width: 1920, height: 1080, size: 345_678)
        )

        let retrying = try #require(reports.first { $0.id == 2 })
        #expect(retrying.nextTryAt == "2026-12-09T03:00:00Z")
        #expect(retrying.attempts == 2)
        #expect(retrying.lastError == "上游暂时不可用，稍后重试")
    }

    @Test("已提交的举报才有 submitted_at 与 expires_at；没有 shots 键也不出错")
    func decodeSubmittedReport() throws {
        let json = """
            {"id":9,"status":"submitted","car_num":"粤B11111","car_type":"01","car_type_label":"蓝牌","report_type":8,
            "report_type_label":"变道不打灯","illegal_addr":"a","locate_addr":"b","description":"","illegal_time":"2026-12-07 08:15:30",
            "lat":1,"lng":2,"clip_start":0,"clip_end":1,"video_name":"v.mp4","video_size":3,"submit_at":"2026-12-09T02:00:00Z",
            "attempts":1,"last_error":"","submitted_at":"2026-12-09T02:00:05Z","expires_at":"2026-12-19T02:00:05Z",
            "created_at":"2026-12-07T10:00:00Z"}
            """
        let report = try JSONDecoder().decode(WeizhangReport.self, from: Data(json.utf8))
        #expect(report.status == .submitted)
        #expect(report.submittedAt == "2026-12-09T02:00:05Z")
        #expect(report.expiresAt == "2026-12-19T02:00:05Z")
        #expect(report.shots.isEmpty)
    }

    @Test("服务器今后加了新状态：原样留着，界面照原样显示")
    func unknownStatusIsKept() throws {
        let json = #""someday""#
        let status = try JSONDecoder().decode(WeizhangReportStatus.self, from: Data(json.utf8))
        #expect(status.rawValue == "someday")
        #expect(String(decoding: try JSONEncoder().encode(status), as: UTF8.self) == json)
    }

    @Test("保存资料的请求体只带有的那一样：空的 set 与 clear 不写")
    func profileChangeEncoding() throws {
        func body(_ change: WeizhangProfileChange) throws -> [String: Any] {
            let data = try JSONEncoder().encode(change)
            return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        let onlySet = try body(WeizhangProfileChange(set: ["name": "新名字"]))
        #expect(Set(onlySet.keys) == ["set"])
        #expect((onlySet["set"] as? [String: String]) == ["name": "新名字"])

        let onlyClear = try body(WeizhangProfileChange(clear: ["mobile"]))
        #expect(Set(onlyClear.keys) == ["clear"])
        #expect((onlyClear["clear"] as? [String]) == ["mobile"])

        let both = try body(WeizhangProfileChange(set: ["name": "甲"], clear: ["token"]))
        #expect(Set(both.keys) == ["set", "clear"])
        #expect(WeizhangProfileChange().isEmpty)
        #expect(!WeizhangProfileChange(clear: ["x"]).isEmpty)
    }
}
