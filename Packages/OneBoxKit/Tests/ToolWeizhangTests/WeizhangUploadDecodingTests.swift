import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 夹具 JSON 的形状抄自后端 `weizhang/uploads.go` 的上传会话与 `ocr.go` 的 `FrameResult`、`PlateResult`；
/// 这里证明每个字段都落到对应的属性上，而不是被默默丢掉。
struct WeizhangUploadDecodingTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    private func decode<Value: Decodable>(_ type: Value.Type, _ name: String) throws -> Value {
        try Fixture.decode(Envelope<Value>.self, from: "weizhang/\(name)").data
    }

    @Test("新建的上传会话：分片怎么切、一片也没收到")
    func decodeCreatedSession() throws {
        let session = try decode(WeizhangUploadSession.self, "upload-created.json")

        #expect(session.id == "0123456789abcdef0123456789abcdef")
        #expect(session.name == "sample-drive.mp4")
        #expect(session.size == 4414)
        #expect(session.chunkSize == 8_388_608)
        #expect(session.totalChunks == 1)
        #expect(session.received.isEmpty)
        #expect(!session.complete)
    }

    @Test("收齐的会话：已收分片与完成标志")
    func decodeCompleteSession() throws {
        let session = try decode(WeizhangUploadSession.self, "upload-complete.json")

        #expect(session.received == [0])
        #expect(session.complete)
    }

    @Test("Go 会把空切片写成 null：已收分片缺了或为 null 都当空")
    func decodeNullReceived() throws {
        let json =
            #"{"id":"x","name":"a.mp4","size":1,"chunk_size":8,"total_chunks":1,"received":null,"complete":false}"#

        let session = try JSONDecoder().decode(WeizhangUploadSession.self, from: Data(json.utf8))
        #expect(session.received.isEmpty)

        let missing = #"{"id":"x","name":"a.mp4","size":1,"chunk_size":8,"total_chunks":1,"complete":false}"#
        #expect(try JSONDecoder().decode(WeizhangUploadSession.self, from: Data(missing.utf8)).received.isEmpty)
    }

    @Test("最后一片可以短，其余是满的")
    func chunkLengths() {
        let session = WeizhangUploadSession(
            id: "x", name: "a", size: 25, chunkSize: 10, totalChunks: 3, received: [], complete: false)

        #expect([0, 1, 2].map(session.chunkLength(at:)) == [10, 10, 5])
    }

    @Test("开始上传的请求带着名字、大小、修改时间，键名与后端一致")
    func encodeUploadInput() throws {
        let input = WeizhangUploadInput(name: "DRIVE0001.MP4", size: 25, lastModified: 1_700_000_000_000)

        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(input)) as? [String: Any]

        #expect(object?["name"] as? String == "DRIVE0001.MP4")
        #expect(object?["size"] as? Int == 25)
        #expect(object?["last_modified"] as? Int == 1_700_000_000_000)
        #expect(object?.count == 3)
    }

    @Test("首帧识别：时间与位置都读到了，连同 OCR 的原文")
    func decodeFrameResult() throws {
        let result = try decode(WeizhangFrameResult.self, "recognize-frame.json")

        #expect(result.time == "2026-12-06 08:11:30")
        #expect(result.hasGPS)
        #expect(result.lat == 22.5)
        #expect(result.lng == 113.5)
        #expect(result.timeText == "2026-12-06 08:11:30")
        #expect(result.gpsText == "E113.5000 N22.5000")
    }

    @Test("只读到时间：没有位置")
    func decodeFramePartial() throws {
        let result = try decode(WeizhangFrameResult.self, "recognize-frame-partial.json")

        #expect(result.time == "2026-12-06 08:11:30")
        #expect(!result.hasGPS)
        #expect(result.gpsText.isEmpty)
    }

    @Test("什么也没读到：都是零值")
    func decodeFrameEmpty() throws {
        let result = try decode(WeizhangFrameResult.self, "recognize-frame-empty.json")

        #expect(result.time.isEmpty)
        #expect(!result.hasGPS)
        #expect(result.timeText.isEmpty)
    }

    @Test("车牌识别：车牌、按位数推断的类型代码与原文")
    func decodePlateResult() throws {
        let result = try decode(WeizhangPlateResult.self, "recognize-plate.json")

        #expect(result.plate == "粤B11111")
        #expect(result.carType == "01")
        #expect(result.text == "粤B11111")
    }
}
