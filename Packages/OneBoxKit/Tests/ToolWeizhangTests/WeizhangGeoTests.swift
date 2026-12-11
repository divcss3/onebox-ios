import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 坐标换算、静态地图与保存举报的接口：路径、查询参数、请求体都与后端、Web 对得上。
/// 夹具 JSON 的形状抄自后端 `weizhang/geo.go` 的 `Place` 与 `reports.go` 的保存接口；任何测试都不向真实的上游或腾讯地图发请求。
struct WeizhangGeoTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    @Test("位置的夹具：两套坐标与地址都落到对应的属性上")
    func decodesAPlace() throws {
        let place = try Fixture.decode(Envelope<WeizhangPlace>.self, from: "weizhang/locate.json").data

        #expect(place.wgs84 == WeizhangLatLng(lat: 22.5, lng: 113.5))
        #expect(place.gcj02 == WeizhangLatLng(lat: 22.5024, lng: 113.5057))
        #expect(place.address == "广东省深圳市示例区示例大道 88 号附近")
        #expect(place.addressError == nil)
    }

    @Test("查不到地址时服务器给原因：address 为空、address_error 有话")
    func decodesAPlaceWithoutAnAddress() throws {
        let place = try Fixture.decode(Envelope<WeizhangPlace>.self, from: "weizhang/locate-no-address.json").data

        #expect(place.address.isEmpty)
        #expect(place.addressError == "地址查询暂时不可用（示例）")
    }

    @Test("坐标取六位小数，不带多余的零，负零写成 0（与浏览器的写法一致）")
    func coordinatesAreWrittenWithSixDecimals() {
        #expect(WeizhangGeo.text(22.5402) == "22.5402")
        #expect(WeizhangGeo.text(114) == "114")
        #expect(WeizhangGeo.text(22.54309649) == "22.543096")
        #expect(WeizhangGeo.text(113.0000004) == "113")
        #expect(WeizhangGeo.text(-0.0000001) == "0")
        #expect(WeizhangGeo.text(-22.5) == "-22.5")
    }

    @Test("换算位置：GET /api/weizhang/geo/locate，带纬度、经度与坐标系")
    func locates() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/weizhang/geo/locate",
            .ok(
                .object([
                    "wgs84": .object(["lat": .number(22.5), "lng": .number(113.5)]),
                    "gcj02": .object(["lat": .number(22.5024), "lng": .number(113.5057)]),
                    "address": .string("示例地址"),
                ])))

        let place = try await LiveWeizhangAPI(client: h.api).locate(
            WeizhangLatLng(lat: 22.54309649, lng: 114.057865), from: .gcj02)

        #expect(place.address == "示例地址")
        let request = try #require(h.transport.lastRequest)
        #expect(request.method == "GET")
        #expect(request.query == "lat=22.543096&lng=114.057865&from=gcj02")
    }

    @Test("静态地图的参数：中心取六位小数，缩放与宽高是整数")
    func mapQuery() {
        let items = WeizhangGeo.mapQuery(
            center: WeizhangLatLng(lat: 22.5402, lng: 114.0637), zoom: 17, width: 608, height: 768)

        #expect(items.map(\.name) == ["lat", "lng", "zoom", "w", "h"])
        #expect(items.map(\.value) == ["22.5402", "114.0637", "17", "608", "768"])
        #expect(WeizhangGeo.mapPath == "/weizhang/geo/map")
    }

    @Test("保存举报：POST 多段表单，meta 是 JSON，截图是按顺序命名的 JPEG 文件")
    func createsAReport() async throws {
        let h = APIHarness()
        let created = try Fixture.decode(Envelope<JSONValue>.self, from: "weizhang/report-created.json").data
        h.transport.stub("POST", "/api/weizhang/reports", .ok(created))
        let meta = WeizhangReportMeta(
            uploadID: "0123456789abcdef0123456789abcdef", clipStart: 1.5, clipEnd: 4, carNum: "粤B11111",
            carType: "01", reportType: 8, illegalAddr: "示例大道", locateAddr: "广东省深圳市", description: "",
            illegalTime: "2026-12-06 08:11:30", lat: 22.5, lng: 113.5, shotTimes: [0.5, 1, 1.5])

        let report = try await LiveWeizhangAPI(client: h.api).createReport(
            meta, shots: [Data("jpeg-one".utf8), Data("jpeg-two".utf8), Data("jpeg-three".utf8)])

        #expect(report.id == 5)
        let request = try #require(h.transport.lastRequest)
        #expect(request.method == "POST")
        #expect(request.header("Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
        let text = try #require(request.bodyText)
        #expect(text.contains(#"name="meta""#))
        for index in 1...3 {
            #expect(text.contains(#"name="shot\#(index)"; filename="shot-\#(index).jpg""#))
        }
        #expect(text.contains("Content-Type: image/jpeg"))
        #expect(text.contains("jpeg-one") && text.contains("jpeg-two") && text.contains("jpeg-three"))
        // meta 里的键名与后端 `reportMeta` 一致，WGS-84 坐标原样放进去。
        for key in [
            "upload_id", "clip_start", "clip_end", "car_num", "car_type", "report_type", "illegal_addr",
            "locate_addr", "description", "illegal_time", "lat", "lng", "shot_times",
        ] {
            #expect(text.contains("\"\(key)\":"), "meta 缺 \(key)")
        }
        #expect(text.contains(#""lat":22.5"#))
        #expect(text.contains(#""shot_times":[0.5,1,1.5]"#))
    }
}
