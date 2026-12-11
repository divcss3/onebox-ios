import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 真实的 `LiveWeizhangAPI` 走桩网络：证明路径、查询串、时限都和后端、Web 对得上。任何测试都不连真实的上游。
struct WeizhangRecordsAPITests {
    private func pageBody(status: String = "0", page: Int = 1) -> JSONValue {
        .object([
            "status": .string(status), "page": .number(Double(page)), "page_size": .number(10),
            "has_more": .bool(true),
            "counts": .object(["pending": .number(3), "success": .number(2), "failed": .number(1)]),
            "items": .array([
                .object([
                    "id": .string("1"), "report_num": .string("FX1"), "query_code": .string("Q1"),
                    "car_num": .string("粤B11111"), "car_type_label": .string("蓝牌"),
                    "report_type_label": .string("变道不打灯"), "illegal_time": .string("2026-12-06 08:15:30"),
                    "report_time": .string(""), "location": .string("示例大道 1 号"), "description": .string(""),
                    "remark": .string(""), "status": .string(status), "failure_reason": .string(""),
                ])
            ]),
        ])
    }

    @Test("读举报记录走 GET /api/weizhang/records?status=…&page=…，带着状态与页码")
    func readsRecords() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/weizhang/records", .ok(pageBody(status: "3", page: 2)))
        let page = try await LiveWeizhangAPI(client: h.api).records(status: "3", page: 2)
        #expect(page.status == "3")
        #expect(page.page == 2)
        #expect(page.items.map(\.carNum) == ["粤B11111"])
        let request = try #require(h.transport.lastRequest)
        #expect(request.method == "GET")
        #expect(request.query == "status=3&page=2")
    }

    @Test("上游慢，时限放宽到 30 秒（与 Web 一致）")
    func recordsHaveALongTimeout() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/weizhang/records", .ok(pageBody()))
        _ = try await LiveWeizhangAPI(client: h.api).records(status: "0", page: 1)
        #expect(h.transport.lastRequest?.urlRequest.timeoutInterval == 30)
    }

    @Test("上游连不上：服务器的原话原样抛出，页面据此就地说明")
    func recordsFailureKeepsTheMessage() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/weizhang/records", .apiFailure(status: 502, message: "上游暂时连不上，请稍后重试"))
        do {
            _ = try await LiveWeizhangAPI(client: h.api).records(status: "0", page: 1)
            Issue.record("应当抛出错误")
        } catch let error as ApiError {
            #expect(error.status == 502)
            #expect(error.message == "上游暂时连不上，请稍后重试")
        } catch {
            Issue.record("意外的错误：\(error)")
        }
    }
}
