import Foundation
import Testing

@testable import ToolWeizhang

struct WeizhangReportUpdateTests {
    @Test("编码 JSON 键与保存举报 meta 里的同名字段一致")
    func encodesWireKeys() throws {
        let update = WeizhangReportUpdate(
            carNum: "粤B12345", carType: "02", reportType: 1, illegalAddr: "深南大道某某路口",
            locateAddr: "广东省深圳市南山区某某街道", description: "", illegalTime: "2026-12-10 08:30:00",
            lat: 22.5431, lng: 114.0579)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let json = String(decoding: try encoder.encode(update), as: UTF8.self)
        #expect(
            json
                == "{\"car_num\":\"粤B12345\",\"car_type\":\"02\",\"description\":\"\",\"illegal_addr\":\"深南大道某某路口\",\"illegal_time\":\"2026-12-10 08:30:00\",\"lat\":22.5431,\"lng\":114.0579,\"locate_addr\":\"广东省深圳市南山区某某街道\",\"report_type\":1}"
        )
    }
}
