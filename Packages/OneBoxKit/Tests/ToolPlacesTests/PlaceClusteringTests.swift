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
                scene: SceneSpec(kind: .sunset, seed: 1, aspect: 0.75), exif: .showcase)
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

    @Test("真实数据：默认视野里光明区的三处合并，放大后分开")
    func realData() {
        let library = Fixed.library()
        func anchors() -> [PlaceAnchor] {
            library.places.map { place in
                let point = MapProjection.project(latitude: place.latitude, longitude: place.longitude)
                return PlaceAnchor(
                    placeID: place.id, x: point.x, y: point.y, items: library.items.filter { $0.placeID == place.id })
            }
        }
        let guangming: Set = ["fenghuang-yinghui", "guangming-farm", "hongqiao-park"]
        // 默认视野：约 36 公里宽、屏幕 402 点宽，64 点约 5.7 公里，也就是单位方块上约 0.00014。
        let wide = PlaceClustering.clusters(anchors: anchors(), minimumGap: 0.00014)
        #expect(wide.contains { Set($0.placeIDs) == guangming })
        // 放大到 1 公里宽的视野：64 点约 160 米，三处各自分开。
        let tight = PlaceClustering.clusters(anchors: anchors(), minimumGap: 0.0000039)
        #expect(tight.count == library.places.count)
    }

    @Test("多个地点的标题：同区写区名，同城写城名，跨城写前两座")
    func titles() {
        let library = Fixed.library()
        func places(_ ids: [String]) -> [Place] { ids.compactMap { library.place(id: $0) } }
        #expect(PlaceTitle.title(for: places(["fenghuang-yinghui"])) == "凤凰英荟城 (光明区)")
        #expect(PlaceTitle.title(for: places(["fenghuang-yinghui", "hongqiao-park"])) == "光明区")
        #expect(PlaceTitle.title(for: places(["shenzhen-bay", "lianhua-mountain"])) == "深圳")
        #expect(PlaceTitle.title(for: places(["shenzhen-bay", "canton-tower"])) == "深圳、广州")
        #expect(PlaceTitle.title(for: places(["shenzhen-bay", "canton-tower", "the-bund"])) == "深圳、广州等 3 座城市")
        #expect(PlaceTitle.title(for: []) == "")
    }
}
