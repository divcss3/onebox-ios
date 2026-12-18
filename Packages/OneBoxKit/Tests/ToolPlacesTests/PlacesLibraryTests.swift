import Foundation
import Testing

@testable import ToolPlaces

struct PlacesLibraryTests {
    @Test("条目按拍摄时间新的在前，编号不重复，每个条目都挂在存在的地点上")
    func invariants() {
        let library = Fixed.library()
        #expect(library.places.count == 3)
        #expect(library.items.count == 13)
        #expect(Set(library.items.map(\.id)).count == 13)
        #expect(library.items.allSatisfy { library.place(id: $0.placeID) != nil })
        #expect(zip(library.items, library.items.dropFirst()).allSatisfy { $0.takenAt >= $1.takenAt })
        #expect(library.items.first?.id == "101")
        #expect(library.items.last?.id == "110")
        #expect(library.snapshot == 7)
        #expect(library.namesRev == 3)
        #expect(library.pending == 0)
        #expect(library.namesError.isEmpty)
    }

    @Test("每个地点的条目与地点表里的数量一致，顺序同总表")
    func itemsByPlace() {
        let library = Fixed.library()
        for spot in Fixed.spots {
            #expect(library.itemsByPlace[spot.id]?.count == spot.count, "\(spot.name) 的条目数对不上")
        }
        #expect(library.itemsByPlace["spot-park"]?.map(\.id) == ["101", "102", "103", "111", "110"])
    }

    @Test("视频带时长、照片没有；长宽比是宽 ÷ 高；修订号原样带上")
    func kindsAndAspect() throws {
        let library = Fixed.library()
        let video = try #require(library.item(id: "103"))
        #expect(video.kind == .video(duration: 12))
        #expect(video.kind.isVideo)
        #expect(abs(video.aspect - 16.0 / 9.0) < 1e-9)
        let portrait = try #require(library.item(id: "102"))
        #expect(portrait.kind == .photo)
        #expect(abs(portrait.aspect - 0.75) < 1e-9)
        #expect(portrait.revision == 1)
        #expect(library.item(id: "999") == nil)
    }

    @Test("条目的图片地址带修订号：库里换了文件，缓存里的旧图就不会再拿到")
    func mediaPaths() throws {
        let item = try #require(Fixed.library().item(id: "104"))
        #expect(item.thumbPath == "/places/media/104/thumb")
        #expect(item.filePath == "/places/media/104/file")
        #expect(item.revisionQuery == [URLQueryItem(name: "v", value: "1")])
    }

    @Test("年月按库的时区算：北京时间元旦 0 点半的一张，在东八区是 2026 年 1 月，在零时区是 2025 年 12 月")
    func yearAndMonthFollowTheLibraryTimeZone() {
        let row = Fixed.row(id: 1, takenAt: Fixed.date(2026, 1, 1, 0, 30))
        func build(offset: Int) -> MediaItem? {
            let wire = PointsWire(
                snapshot: 1, tzOffset: offset, namesRev: 0, pending: 0, namesError: "", spots: Fixed.spots,
                points: [row])
            return PlacesLibrary(wire: wire).items.first
        }
        #expect(build(offset: 28800)?.year == 2026)
        #expect(build(offset: 28800)?.month == 1)
        #expect(build(offset: 0)?.year == 2025)
        #expect(build(offset: 0)?.month == 12)
    }

    @Test("坏行直接略过：长度不够、时间为 0、地点下标越界、编号不是整数")
    func badRowsAreSkipped() {
        let moment = Fixed.date(2026, 1, 2, 10, 0)
        let good = Fixed.row(id: 1, takenAt: moment)
        var noTime = Fixed.row(id: 2, takenAt: moment)
        noTime[PointRow.takenAt] = 0
        var badSpot = Fixed.row(id: 3, takenAt: moment)
        badSpot[PointRow.spot] = 9
        var fractional = Fixed.row(id: 4, takenAt: moment)
        fractional[PointRow.id] = 4.5
        let wire = PointsWire(
            snapshot: 1, tzOffset: Fixed.tzOffset, namesRev: 0, pending: 0, namesError: "", spots: Fixed.spots,
            points: [good, noTime, badSpot, fractional, Array(good.prefix(5)), []])
        #expect(PlacesLibrary(wire: wire).items.map(\.id) == ["1"])
    }

    @Test("视频时长四舍五入成整秒，负数收成 0")
    func videoDurationIsWhole() {
        let moment = Fixed.date(2026, 1, 2, 10, 0)
        let rows = [
            Fixed.row(id: 1, takenAt: moment, video: true, duration: 12.4),
            Fixed.row(id: 2, takenAt: moment.addingTimeInterval(-60), video: true, duration: -3),
        ]
        let wire = PointsWire(
            snapshot: 1, tzOffset: Fixed.tzOffset, namesRev: 0, pending: 0, namesError: "", spots: Fixed.spots,
            points: rows)
        let library = PlacesLibrary(wire: wire)
        #expect(library.item(id: "1")?.kind == .video(duration: 12))
        #expect(library.item(id: "2")?.kind == .video(duration: 0))
    }

    @Test("尺寸缺失时按 4:3 横拍算，极端的长宽比收进 1:4 到 4:1")
    func aspectIsClamped() {
        #expect(PlacesLibrary.aspect(width: 0, height: 0) == 4.0 / 3.0)
        #expect(PlacesLibrary.aspect(width: 4000, height: 0) == 4.0 / 3.0)
        #expect(PlacesLibrary.aspect(width: 10_000, height: 100) == 4)
        #expect(PlacesLibrary.aspect(width: 100, height: 10_000) == 0.25)
        #expect(PlacesLibrary.aspect(width: 3000, height: 2000) == 1.5)
    }

    @Test("空库什么也没有")
    func emptyLibrary() {
        #expect(PlacesLibrary.empty.items.isEmpty)
        #expect(PlacesLibrary.empty.places.isEmpty)
        #expect(PlacesLibrary.empty.item(id: "1") == nil)
    }

    @Test("地点标题：名字加区；没有名字退回城市，再没有就是未命名；区与名字相同不重复")
    func placeTitles() {
        func place(_ name: String, _ district: String, _ city: String) -> Place {
            Place(id: "x", name: name, district: district, city: city, latitude: 0, longitude: 0)
        }
        #expect(place("示例公园", "南山区", "深圳市").title == "示例公园 (南山区)")
        #expect(place("南山区", "南山区", "深圳市").title == "南山区")
        #expect(place("示例公园", "", "深圳市").title == "示例公园")
        #expect(place("", "", "深圳市").title == "深圳市")
        #expect(place("", "南山区", "深圳市").title == "深圳市")
        #expect(place("", "", "").title == "未命名地点")
    }

    @Test("地点留着服务器给的 WGS-84，另算一份地图坐标：深圳的偏出几百米，海外的原样")
    func placeCarriesMapCoordinates() {
        let shenzhen = Place(id: "a", name: "", district: "", city: "", latitude: 22.54, longitude: 113.93)
        #expect(shenzhen.latitude == 22.54 && shenzhen.longitude == 113.93)
        // 数值来自后端 `places/gcj.go` 的同一个算法。
        #expect(abs(shenzhen.mapLatitude - 22.536964143) < 1e-8)
        #expect(abs(shenzhen.mapLongitude - 113.934864066) < 1e-8)

        let tokyo = Place(id: "b", name: "", district: "", city: "", latitude: 35.6762, longitude: 139.6503)
        #expect(tokyo.mapLatitude == 35.6762 && tokyo.mapLongitude == 139.6503)
    }

    @Test("地点能按名字、区或城市里的一段认出来，词要先转成小写")
    func placeMatching() {
        let place = Place(
            id: "x", name: "Sample Park", district: "南山区", city: "深圳市", latitude: 0, longitude: 0)
        #expect(place.matches("sample"))
        #expect(place.matches("南山"))
        #expect(place.matches("深圳"))
        #expect(!place.matches("广州"))
    }
}
