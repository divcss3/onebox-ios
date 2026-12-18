import Foundation
import Testing

@testable import ToolPlaces

struct PlaceClusteringTests {
    private func anchor(_ id: String, _ latitude: Double, _ longitude: Double, count: Int, day: Int = 1) -> PlaceAnchor
    {
        let point = MapProjection.project(latitude: latitude, longitude: longitude)
        let items = (0..<count).map { index in
            MediaItem(
                id: "\(id)-\(index)", placeID: id, kind: .photo, takenAt: Fixed.date(2026, 12, day, 10, index),
                year: 2026, month: 12, aspect: 0.75, revision: 1)
        }
        return PlaceAnchor(placeID: id, x: point.x, y: point.y, items: items)
    }

    @Test("投影来回换算回到原来的经纬度")
    func projectionRoundTrip() {
        for (latitude, longitude) in [(22.7512, 113.9231), (-33.86, 151.21), (64.1, -21.9), (0, 0)] {
            let point = MapProjection.project(latitude: latitude, longitude: longitude)
            let back = MapProjection.coordinate(x: point.x, y: point.y)
            #expect(abs(back.latitude - latitude) < 1e-9)
            #expect(abs(back.longitude - longitude) < 1e-9)
        }
    }

    @Test("北京在上海西北，墨卡托的 y 向南增大")
    func projectionOrientation() {
        let beijing = MapProjection.project(latitude: 39.9, longitude: 116.4)
        let shanghai = MapProjection.project(latitude: 31.2, longitude: 121.5)
        #expect(beijing.y < shanghai.y)
        #expect(beijing.x < shanghai.x)
    }

    @Test("距离小于阈值的地点合成一个气泡，远的各自一个")
    func mergesNearby() {
        let near1 = anchor("a", 22.7512, 113.9231, count: 5)
        let near2 = anchor("b", 22.7731, 113.9454, count: 3)
        let far = anchor("c", 22.5063, 113.9565, count: 4)
        let gap = 0.0005  // 单位方块上约 20 公里，把前两个并起来、不碰第三个
        let clusters = PlaceClustering.clusters(anchors: [near1, near2, far], minimumGap: gap)
        #expect(clusters.count == 2)
        let merged = clusters.first { $0.placeIDs.count == 2 }
        #expect(merged?.placeIDs == ["a", "b"])
        #expect(merged?.count == 8)
        #expect(clusters.first { $0.placeIDs == ["c"] }?.count == 4)
    }

    @Test("阈值小到谁也碰不到时，每个地点自成一个气泡，位置不变")
    func keepsPositionsWhenZoomedIn() throws {
        let clusters = PlaceClustering.clusters(
            anchors: [anchor("a", 22.7512, 113.9231, count: 2), anchor("b", 22.7731, 113.9454, count: 2)],
            minimumGap: 1e-9)
        #expect(clusters.count == 2)
        let a = try #require(clusters.first { $0.id == "a" })
        #expect(abs(a.latitude - 22.7512) < 1e-9 && abs(a.longitude - 113.9231) < 1e-9)
    }

    @Test("合并后的气泡落在按条目数加权的重心上，条目多的一方影响更大")
    func weightedCentroid() throws {
        let heavy = anchor("heavy", 22.0, 114.0, count: 9)
        let light = anchor("light", 22.1, 114.1, count: 1)
        let merged = try #require(PlaceClustering.clusters(anchors: [heavy, light], minimumGap: 1).first)
        #expect(abs(merged.latitude - 22.01) < 0.01)
        #expect(abs(merged.longitude - 114.01) < 0.01)
    }

    @Test("结果与输入顺序无关，气泡的 id 由成员排序拼成")
    func orderIndependent() {
        let anchors = [
            anchor("c", 22.50, 113.95, count: 4), anchor("a", 22.75, 113.92, count: 5),
            anchor("b", 22.77, 113.94, count: 5),
        ]
        let forward = PlaceClustering.clusters(anchors: anchors, minimumGap: 0.0005)
        let backward = PlaceClustering.clusters(anchors: anchors.reversed(), minimumGap: 0.0005)
        #expect(forward == backward)
        #expect(forward.contains { $0.id == "a+b" })
    }

    @Test("气泡里的条目新的在前，封面是最新的一张")
    func itemsNewestFirst() throws {
        let older = anchor("a", 22.7512, 113.9231, count: 2, day: 3)
        let newer = anchor("b", 22.7513, 113.9232, count: 2, day: 9)
        let merged = try #require(PlaceClustering.clusters(anchors: [older, newer], minimumGap: 0.0005).first)
        #expect(merged.itemIDs.first?.hasPrefix("b-") == true)
        #expect(merged.coverItemID == merged.itemIDs[0])
        #expect(merged.itemIDs.count == 4)
    }

    @Test("没有条目的地点不出现")
    func skipsEmptyAnchors() {
        let empty = PlaceAnchor(placeID: "x", x: 0.5, y: 0.5, items: [])
        #expect(PlaceClustering.clusters(anchors: [empty], minimumGap: 1).isEmpty)
    }

    @Test("小库里：拉远时三个地点合成一个气泡，放大后各自分开")
    func fixedLibrary() {
        let library = Fixed.library()
        func anchors() -> [PlaceAnchor] {
            library.places.map { place in
                let point = MapProjection.project(latitude: place.mapLatitude, longitude: place.mapLongitude)
                return PlaceAnchor(
                    placeID: place.id, x: point.x, y: point.y, items: library.items.filter { $0.placeID == place.id })
            }
        }
        // 三个地点两两相隔约 0.001（单位方块上，约 40 公里），0.01 全并、0.0001 全分。
        let wide = PlaceClustering.clusters(anchors: anchors(), minimumGap: 0.01)
        #expect(wide.count == 1)
        #expect(wide.first?.count == 13)
        let tight = PlaceClustering.clusters(anchors: anchors(), minimumGap: 0.0001)
        #expect(tight.count == library.places.count)
    }

    @Test("多个地点的标题：同区写区名，同城写城名，跨城写前两座；没起好名字的不算")
    func titles() {
        func place(_ id: String, _ name: String, _ district: String, _ city: String) -> Place {
            Place(id: id, name: name, district: district, city: city, latitude: 0, longitude: 0)
        }
        let park = place("park", "示例公园", "南山区", "深圳市")
        let garden = place("garden", "示例花园", "南山区", "深圳市")
        let pier = place("pier", "示例码头", "滨海区", "深圳市")
        let tower = place("tower", "示例塔", "天河区", "广州市")
        let bund = place("bund", "示例外滩", "黄浦区", "上海市")
        let unnamed = place("unnamed", "", "", "")
        #expect(PlaceTitle.title(for: [park]) == "示例公园 (南山区)")
        #expect(PlaceTitle.title(for: [park, garden]) == "南山区")
        #expect(PlaceTitle.title(for: [park, pier]) == "深圳市")
        #expect(PlaceTitle.title(for: [park, tower]) == "深圳市、广州市")
        #expect(PlaceTitle.title(for: [park, tower, bund]) == "深圳市、广州市等 3 座城市")
        #expect(PlaceTitle.title(for: [park, unnamed]) == "南山区")
        #expect(PlaceTitle.title(for: [unnamed, unnamed]) == "未命名地点")
        #expect(PlaceTitle.title(for: [unnamed]) == "未命名地点")
        #expect(PlaceTitle.title(for: []) == "")
    }
}
