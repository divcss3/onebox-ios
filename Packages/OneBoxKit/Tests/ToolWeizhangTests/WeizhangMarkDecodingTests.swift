import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 夹具 JSON 的形状抄自后端 `weizhang/marks.go` 与云服务 `weizhang_time` 的契约（`testdata/marks-contract.json`）；
/// 这里证明每个字段都落到对应的属性上，而不是被默默丢掉。
struct WeizhangMarkDecodingTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    private func decode<Value: Decodable>(_ type: Value.Type, _ name: String) throws -> Value {
        try Fixture.decode(Envelope<Value>.self, from: "weizhang/\(name)").data
    }

    @Test("打点列表：编号、设备、设备记录号、时刻、来源、上传时刻与总数都读到了")
    func decodesTheList() throws {
        let list = try decode(WeizhangMarkList.self, "marks-default.json")
        #expect(list.count == 3)
        #expect(list.records.map(\.id) == [12, 11, 10])
        let first = try #require(list.records.first)
        #expect(first.deviceId == "AA:BB:CC:DD:EE:FF")
        #expect(first.recordId == 98)
        #expect(first.epochMs == 1_796_653_825_000)
        #expect(first.source == "RF")
        #expect(first.uploadedAt == 1_796_654_000_000)
    }

    @Test("没有打点：空列表，总数为 0")
    func decodesTheEmptyList() throws {
        let list = try decode(WeizhangMarkList.self, "marks-empty.json")
        #expect(list.records.isEmpty)
        #expect(list.count == 0)
    }

    @Test("清空的回答：删掉了几条")
    func decodesTheClearResult() throws {
        #expect(try decode(WeizhangClearResult.self, "marks-cleared.json").deleted == 3)
    }

    @Test("上报全部成功：收下几条、新增几条、云端已有几条、收下的设备记录号，没有失败")
    func decodesAFullReport() throws {
        let result = try decode(WeizhangReportResult.self, "marks-report.json")
        #expect(result.uploaded == 2)
        #expect(result.created == 2)
        #expect(result.duplicated == 0)
        #expect(result.uploadedIDs == [101, 102])
        #expect(result.failure.isEmpty)
    }

    @Test("上报中途失败：失败的原话也读到了，已收下的仍在")
    func decodesAPartialReport() throws {
        let result = try decode(WeizhangReportResult.self, "marks-report-partial.json")
        #expect(result.uploaded == 1)
        #expect(result.duplicated == 1)
        #expect(result.uploadedIDs == [101])
        #expect(result.failure == "连不上打点服务")
    }

    @Test("Go 把空切片写成 null：收下的编号读成空数组，而不是整份回答解码失败")
    func nullUploadedIDsAreEmpty() throws {
        let json = #"{"uploaded":0,"created":0,"duplicated":0,"uploaded_ids":null,"failure":"连不上打点服务"}"#
        let result = try JSONDecoder().decode(WeizhangReportResult.self, from: Data(json.utf8))
        #expect(result.uploadedIDs.isEmpty)
        #expect(result.failure == "连不上打点服务")
    }

    @Test("上报的请求体：键名是后端约定的 device_id 与驼峰的记录字段")
    func encodesTheReportRequest() throws {
        let request = WeizhangReportRequest(
            deviceID: "AA:BB:CC:DD:EE:FF",
            records: [WeizhangReportRecord(recordId: 101, epochMs: 1_796_695_200_000, source: "RF")])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let text = String(decoding: try encoder.encode(request), as: UTF8.self)
        #expect(
            text
                == #"{"device_id":"AA:BB:CC:DD:EE:FF","records":[{"epochMs":1796695200000,"recordId":101,"source":"RF"}]}"#
        )
    }
}
