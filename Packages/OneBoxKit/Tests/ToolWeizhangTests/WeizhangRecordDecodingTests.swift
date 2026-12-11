import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 夹具 JSON 的形状抄自后端 `weizhang/records.go` 的 `RecordsPage`、`RecordView`；
/// 这里证明每个字段都落到对应的属性上，而不是被默默丢掉。
struct WeizhangRecordDecodingTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    private func decode(_ name: String) throws -> WeizhangRecordsPage {
        try Fixture.decode(Envelope<WeizhangRecordsPage>.self, from: "weizhang/\(name)").data
    }

    @Test("受理中第一页：状态、页码、每页条数、是否还有、三类计数、十条记录都读到了")
    func decodePendingPageOne() throws {
        let page = try decode("records-pending-page1.json")
        #expect(page.status == "0")
        #expect(page.page == 1)
        #expect(page.pageSize == 10)
        #expect(page.hasMore)
        #expect(page.counts == WeizhangRecordCounts(pending: 13, success: 2, failed: 2))
        #expect(page.items.count == 10)

        let first = try #require(page.items.first)
        #expect(first.id == "20261200001")
        #expect(first.reportNum == "FX20261200001")
        #expect(first.queryCode == "Q000001")
        #expect(first.carNum == "粤B11111")
        #expect(first.carTypeLabel == "蓝牌")
        #expect(first.reportTypeLabel == "占公交车道")
        #expect(first.illegalTime == "2026-12-06 08:11:30")
        #expect(first.reportTime == "2026-12-06 09:11:12")
        #expect(first.location == "示例大道 1 号")
        #expect(first.description == "示例补充描述：前方车辆未打转向灯变道。")
        #expect(first.remark.isEmpty)
        #expect(first.status == "0")
        #expect(first.failureReason.isEmpty)
        #expect(first.local == nil)
    }

    @Test("第二页：没有更多")
    func decodePendingPageTwo() throws {
        let page = try decode("records-pending-page2.json")
        #expect(page.page == 2)
        #expect(!page.hasMore)
        #expect(page.items.map(\.id) == ["20261200011", "20261200012", "20261200013"])
    }

    @Test("审核通过：有本地副本的那条带着完整的本地举报")
    func decodeApprovedWithLocalCopy() throws {
        let page = try decode("records-success.json")
        #expect(page.status == "3")
        let withLocal = try #require(page.items.first)
        let local = try #require(withLocal.local)
        #expect(local.id == 5)
        #expect(local.status == .submitted)
        #expect(local.submittedAt == "2026-12-06T01:30:00Z")
        #expect(local.expiresAt == "2026-12-16T01:30:00Z")
        #expect(page.items.last?.local == nil, "对不上本地举报的没有副本")
    }

    @Test("审核未通过：上游给的原因读到了")
    func decodeRejectedReasons() throws {
        let page = try decode("records-rejected.json")
        #expect(page.items.map(\.failureReason) == ["示例原因：证据不足，无法认定违法事实", "示例原因：车牌号码与视频不符"])
        #expect(page.items.allSatisfy { $0.status == "4" })
    }

    @Test("什么都没有：条目是空的，计数是零")
    func decodeEmpty() throws {
        let page = try decode("records-empty.json")
        #expect(page.items.isEmpty)
        #expect(page.counts == WeizhangRecordCounts(pending: 0, success: 0, failed: 0))
        #expect(!page.hasMore)
    }

    @Test("Go 把空切片写成 null：items 为 null 或缺了都当空")
    func nullItemsAreEmpty() throws {
        let json = """
            {"status":"0","page":1,"page_size":10,"has_more":false,
            "counts":{"pending":0,"success":0,"failed":0},"items":null}
            """
        let page = try JSONDecoder().decode(WeizhangRecordsPage.self, from: Data(json.utf8))
        #expect(page.items.isEmpty)
    }

    @Test("上游的编号是长整数，服务器当字符串给：原样留着，一位不丢")
    func longIDsStayIntact() throws {
        let json = """
            {"id":"9007199254740993","report_num":"","query_code":"","car_num":"粤B11111","car_type_label":"",
            "report_type_label":"其他","illegal_time":"","report_time":"","location":"","description":"",
            "remark":"","status":"0","failure_reason":""}
            """
        let item = try JSONDecoder().decode(WeizhangRecordItem.self, from: Data(json.utf8))
        #expect(item.id == "9007199254740993", "转成浮点就是 ...992 了")
    }

    @Test("服务器今后见到别的状态码也原样给：能读，页面照样显示")
    func unknownStatusIsKept() throws {
        let json = """
            {"id":"1","report_num":"","query_code":"","car_num":"粤B11111","car_type_label":"",
            "report_type_label":"其他","illegal_time":"","report_time":"","location":"","description":"",
            "remark":"","status":"7","failure_reason":""}
            """
        let item = try JSONDecoder().decode(WeizhangRecordItem.self, from: Data(json.utf8))
        #expect(item.status == "7")
        #expect(WeizhangFormat.describeStatus(item.status).label == "7")
    }
}
