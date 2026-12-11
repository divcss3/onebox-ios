import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 真实的 `LiveWeizhangAPI` 走桩网络：证明路径、查询串、请求体、时限都和后端、Web 对得上。
/// 任何测试都不连真实的云服务，也不会真的上报。
struct WeizhangMarksAPITests {
    private func listBody() -> JSONValue {
        .object([
            "records": .array([
                .object([
                    "id": .number(12), "deviceId": .string("AA:BB:CC:DD:EE:FF"), "recordId": .number(98),
                    "epochMs": .number(1_796_653_825_000), "source": .string("RF"),
                    "uploadedAt": .number(1_796_654_000_000),
                ])
            ]),
            "count": .number(1),
        ])
    }

    @Test("读打点列表走 GET /api/weizhang/marks")
    func readsTheList() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/weizhang/marks", .ok(listBody()))
        let list = try await LiveWeizhangAPI(client: h.api).marks()
        #expect(list.records.map(\.id) == [12])
        #expect(h.transport.lastRequest?.method == "GET")
    }

    @Test("删一条走 DELETE /api/weizhang/marks/:id，编号是云服务给的那一个")
    func removesOne() async throws {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/weizhang/marks/12", .ok())
        try await LiveWeizhangAPI(client: h.api).removeMark(id: 12)
        #expect(h.transport.lastRequest?.method == "DELETE")
        #expect(h.transport.lastRequest?.path == "/api/weizhang/marks/12")
    }

    @Test("云服务说没有这一条：404 原样抛出，由页面决定当成已经删掉")
    func removeOfAGoneMarkIsA404() async {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/weizhang/marks/12", .apiFailure(status: 404, message: "没有这条打点"))
        do {
            try await LiveWeizhangAPI(client: h.api).removeMark(id: 12)
            Issue.record("应当抛出错误")
        } catch let error as ApiError {
            #expect(error.status == 404)
        } catch {
            Issue.record("意外的错误：\(error)")
        }
    }

    @Test("清空走 DELETE /api/weizhang/marks?up_to=N，只清到页面看见的最大编号，回的是删掉几条")
    func clearsUpTo() async throws {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/weizhang/marks", .ok(.object(["deleted": .number(3)])))
        let deleted = try await LiveWeizhangAPI(client: h.api).clearMarks(upTo: 12)
        #expect(deleted == 3)
        #expect(h.transport.lastRequest?.query == "up_to=12")
    }

    @Test("上报走 POST /api/weizhang/marks/report，请求体是设备编号与记录，时限放宽到 60 秒（与 Web 一致）")
    func reportsRecords() async throws {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/weizhang/marks/report",
            .ok(
                .object([
                    "uploaded": .number(1), "created": .number(1), "duplicated": .number(0),
                    "uploaded_ids": .array([.number(101)]), "failure": .string(""),
                ])))
        let result = try await LiveWeizhangAPI(client: h.api).reportMarks(
            deviceID: "AA:BB:CC:DD:EE:FF",
            records: [WeizhangReportRecord(recordId: 101, epochMs: 1_796_695_200_000, source: "RF")])
        #expect(result.uploadedIDs == [101])
        let request = try #require(h.transport.lastRequest)
        #expect(
            request.bodyText
                == #"{"device_id":"AA:BB:CC:DD:EE:FF","records":[{"epochMs":1796695200000,"recordId":101,"source":"RF"}]}"#
        )
        #expect(request.urlRequest.timeoutInterval == 60)
    }

    @Test("云服务连不上：服务器的原话原样抛出")
    func reportFailureKeepsTheMessage() async {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/weizhang/marks/report", .apiFailure(status: 502, message: "连不上打点服务，请稍后再试"))
        do {
            _ = try await LiveWeizhangAPI(client: h.api).reportMarks(
                deviceID: "AA:BB:CC:DD:EE:FF", records: [WeizhangReportRecord(recordId: 1, epochMs: 1, source: "RF")])
            Issue.record("应当抛出错误")
        } catch let error as ApiError {
            #expect(error.status == 502)
            #expect(error.message == "连不上打点服务，请稍后再试")
        } catch {
            Issue.record("意外的错误：\(error)")
        }
    }
}
