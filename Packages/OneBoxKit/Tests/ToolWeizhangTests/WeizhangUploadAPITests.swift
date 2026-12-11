import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 真实的 `LiveWeizhangAPI` 走桩网络：证明上传与识别的路径、请求体、请求头、时限都和后端、Web 对得上。
/// 任何测试都不连真实的 OCR 服务，也不向上游提交任何东西。
struct WeizhangUploadAPITests {
    private let id = String(repeating: "a", count: 32)

    private func sessionBody(received: [Int] = [], complete: Bool = false) -> JSONValue {
        .object([
            "id": .string(id), "name": .string("DRIVE0001.MP4"), "size": .number(25), "chunk_size": .number(10),
            "total_chunks": .number(3), "received": .array(received.map { .number(Double($0)) }),
            "complete": .bool(complete),
        ])
    }

    @Test("开始上传：POST /api/weizhang/uploads，请求体是名字、大小与毫秒修改时间")
    func createsAnUpload() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/weizhang/uploads", .ok(sessionBody()))

        let session = try await LiveWeizhangAPI(client: h.api).createUpload(
            WeizhangUploadInput(name: "DRIVE0001.MP4", size: 25, lastModified: 1_700_000_000_000))

        #expect(session.id == id)
        #expect(session.totalChunks == 3)
        let request = try #require(h.transport.lastRequest)
        #expect(request.method == "POST")
        #expect(request.header("Content-Type") == "application/json")
        let body = try #require(request.body)
        let object = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(object["name"] as? String == "DRIVE0001.MP4")
        #expect(object["size"] as? Int == 25)
        #expect(object["last_modified"] as? Int == 1_700_000_000_000)
    }

    @Test("服务器已经有同一个文件的会话时（200）接上它，已收分片读得出来")
    func resumesAnExistingSession() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/weizhang/uploads", .ok(sessionBody(received: [0, 2])))

        let session = try await LiveWeizhangAPI(client: h.api).createUpload(
            WeizhangUploadInput(name: "DRIVE0001.MP4", size: 25, lastModified: 1))

        #expect(session.received == [0, 2])
    }

    @Test("查会话：GET /api/weizhang/uploads/:id")
    func readsAnUpload() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/weizhang/uploads/\(id)", .ok(sessionBody(received: [0, 1, 2], complete: true)))

        let session = try await LiveWeizhangAPI(client: h.api).upload(id: id)

        #expect(session.complete)
        #expect(h.transport.lastRequest?.method == "GET")
    }

    @Test("传一片：PUT 原始字节，不是 JSON，时限放宽到 300 秒（与 Web 一致）")
    func putsAChunkAsRawBytes() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/weizhang/uploads/\(id)/chunks/2", .ok(sessionBody(received: [2])))
        let bytes = Data([1, 2, 3, 4, 5])

        let session = try await LiveWeizhangAPI(client: h.api).putChunk(id: id, index: 2, bytes: bytes)

        #expect(session.received == [2])
        let request = try #require(h.transport.lastRequest)
        #expect(request.method == "PUT")
        #expect(request.body == bytes)
        #expect(request.header("Content-Type") == "application/octet-stream")
        #expect(request.urlRequest.timeoutInterval == 300)
    }

    @Test("删上传：DELETE /api/weizhang/uploads/:id")
    func deletesAnUpload() async throws {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/weizhang/uploads/\(id)", .ok())

        try await LiveWeizhangAPI(client: h.api).deleteUpload(id: id)

        #expect(h.transport.lastRequest?.method == "DELETE")
    }

    @Test("服务器拒绝时原话原样抛出：不重试的失败靠状态码判断，用户靠这句话知道原因")
    func keepsTheServerMessage() async {
        let h = APIHarness()
        h.transport.stub("POST", "/api/weizhang/uploads", .apiFailure(status: 507, message: "服务器的磁盘空间不足"))

        do {
            _ = try await LiveWeizhangAPI(client: h.api).createUpload(
                WeizhangUploadInput(name: "a.mp4", size: 1, lastModified: 1))
            Issue.record("应当抛出错误")
        } catch let error as ApiError {
            #expect(error.status == 507)
            #expect(error.message == "服务器的磁盘空间不足")
        } catch {
            Issue.record("意外的错误：\(error)")
        }
    }

    @Test("识别首帧：POST JPEG 原图，时限 90 秒（与 Web 一致）")
    func recognizesAFrame() async throws {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/weizhang/recognize/frame",
            .ok(
                .object([
                    "time": .string("2026-12-06 08:11:30"), "has_gps": .bool(true), "lat": .number(22.5),
                    "lng": .number(113.5), "time_text": .string("t"), "gps_text": .string("g"),
                ])))
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xD9])

        let result = try await LiveWeizhangAPI(client: h.api).recognizeFrame(jpeg: jpeg)

        #expect(result.time == "2026-12-06 08:11:30")
        #expect(result.hasGPS)
        let request = try #require(h.transport.lastRequest)
        #expect(request.method == "POST")
        #expect(request.body == jpeg)
        #expect(request.header("Content-Type") == "image/jpeg")
        #expect(request.urlRequest.timeoutInterval == 90)
    }

    @Test("识别车牌：POST 图片原样，内容类型由调用方给")
    func recognizesAPlate() async throws {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/weizhang/recognize/plate",
            .ok(.object(["plate": .string("粤B11111"), "car_type": .string("01"), "text": .string("粤B11111")])))
        let png = Data([0x89, 0x50, 0x4E, 0x47])

        let result = try await LiveWeizhangAPI(client: h.api).recognizePlate(image: png, contentType: "image/png")

        #expect(result.plate == "粤B11111")
        let request = try #require(h.transport.lastRequest)
        #expect(request.body == png)
        #expect(request.header("Content-Type") == "image/png")
        #expect(request.urlRequest.timeoutInterval == 90)
    }

    @Test("OCR 服务不可用：服务器的解释原样抛出")
    func recognitionFailureKeepsTheMessage() async {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/weizhang/recognize/frame", .apiFailure(status: 502, message: "OCR 服务暂时不可用"))

        do {
            _ = try await LiveWeizhangAPI(client: h.api).recognizeFrame(jpeg: Data([1]))
            Issue.record("应当抛出错误")
        } catch let error as ApiError {
            #expect(error.status == 502)
            #expect(error.message == "OCR 服务暂时不可用")
        } catch {
            Issue.record("意外的错误：\(error)")
        }
    }
}
