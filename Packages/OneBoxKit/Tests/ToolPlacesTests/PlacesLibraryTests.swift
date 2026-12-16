import Foundation
import Testing

@testable import ToolPlaces

struct PlacesLibraryTests {
    @Test("编号不重复，每个条目都挂在存在的地点上，新的在前")
    func invariants() {
        let library = Fixed.library()
        #expect(Set(library.places.map(\.id)).count == library.places.count)
        #expect(Set(library.items.map(\.id)).count == library.items.count)
        #expect(library.items.allSatisfy { library.place(id: $0.placeID) != nil })
        #expect(zip(library.items, library.items.dropFirst()).allSatisfy { $0.takenAt >= $1.takenAt })
    }

    @Test("有足够的地点与条目，照片与视频混着，每个地点至少有一张")
    func volume() {
        let library = Fixed.library()
        #expect(library.places.count >= 25)
        #expect(library.items.count >= 200)
        #expect(library.items.contains { $0.kind.isVideo })
        #expect(library.items.contains { !$0.kind.isVideo })
        for place in library.places {
            #expect(library.items.contains { $0.placeID == place.id }, "\(place.name) 没有条目")
        }
    }

    @Test("今天最新的一张是凤凰英荟城的 15:58，EXIF 就是设计稿的示例")
    func showcase() throws {
        let library = Fixed.library()
        let newest = try #require(library.items.first)
        #expect(newest.placeID == "fenghuang-yinghui")
        #expect(newest.takenAt == Fixed.date(2026, 12, 16, 15, 58))
        #expect(newest.exif == ExifInfo.showcase)
        #expect(library.place(id: newest.placeID)?.title == "凤凰英荟城 (光明区)")
        #expect(!library.defaultFavoriteIDs.contains(newest.id))
    }

    @Test("第一个地点的视频时长就是设计稿里的 0:15 与 1:24")
    func firstPlaceVideos() {
        let library = Fixed.library()
        let durations = library.items.filter { $0.placeID == "fenghuang-yinghui" }.compactMap(\.kind.duration)
        #expect(Set(durations).isSuperset(of: [15, 84]))
        #expect(Set(durations.map(PlacesFormat.duration)).isSuperset(of: ["0:15", "1:24"]))
    }

    @Test("同一天、同一份种子生成出完全一样的数据")
    func deterministic() {
        #expect(Fixed.library().items == Fixed.library().items)
    }

    @Test("默认收藏是真实存在的条目，数量不多不少")
    func favorites() {
        let library = Fixed.library()
        let ids = Set(library.items.map(\.id))
        #expect(library.defaultFavoriteIDs.isSubset(of: ids))
        #expect((20...80).contains(library.defaultFavoriteIDs.count))
    }

    @Test("EXIF 读数自洽：视频是 MOV、照片是 HEIF 或 JPEG，宽高与长宽比同向")
    func exifConsistency() {
        for item in Fixed.library().items {
            if item.kind.isVideo {
                #expect(item.exif.format == "MOV")
            } else {
                #expect(["HEIF", "JPEG"].contains(item.exif.format))
            }
            #expect((item.exif.width < item.exif.height) == (item.scene.aspect < 1), "\(item.id) 的方向对不上")
            #expect(item.exif.fileSizeKB > 0 && item.exif.iso > 0 && item.exif.shutter > 0)
        }
    }

    @Test("定位的模拟位置离任何一个地点都有一段距离：蓝点不会被气泡盖住")
    func currentLocationIsClearOfPlaces() {
        let here = MapProjection.project(
            latitude: PlacesLibrary.currentLocation.latitude, longitude: PlacesLibrary.currentLocation.longitude)
        for place in Fixed.library().places {
            let there = MapProjection.project(latitude: place.latitude, longitude: place.longitude)
            let gap = ((here.x - there.x) * (here.x - there.x) + (here.y - there.y) * (here.y - there.y)).squareRoot()
            // 单位方块上 1/2^20 约等于 38 米。
            #expect(gap > 1.0 / 1_048_576 * 8, "\(place.name) 离定位点太近")
        }
    }
}
