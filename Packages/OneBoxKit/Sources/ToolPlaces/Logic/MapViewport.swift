import Foundation

/// MapViewport 是地图此刻看到的范围，写在投影平面（`MapProjection` 的单位方块）上，再带上地图视图的宽度（点）。
/// 聚合只需要「每个投影单位占多少点」，不必依赖 MapKit 的类型，也就能在单测里随意摆一个视野。
struct MapViewport: Equatable, Sendable {
    var minX: Double
    var minY: Double
    var width: Double
    var height: Double
    /// viewWidth 是地图视图的宽度（点）。
    var viewWidth: Double

    /// pointsPerUnit 是投影平面上一个单位对应多少点：越放大越大。
    var pointsPerUnit: Double { viewWidth / width }

    /// contains 判断一个点是否在视野内；`margin` 是向外多算的比例，让刚出边缘的气泡不至于一滑就消失。
    func contains(x: Double, y: Double, margin: Double = 0) -> Bool {
        let dx = width * margin
        let dy = height * margin
        return x >= minX - dx && x <= minX + width + dx && y >= minY - dy && y <= minY + height + dy
    }

    /// region 把经纬度范围换成视野：`span` 是纬度与经度方向的跨度（度）。
    static func region(
        latitude: Double, longitude: Double, latitudeSpan: Double, longitudeSpan: Double, viewWidth: Double
    ) -> MapViewport {
        let northWest = MapProjection.project(
            latitude: latitude + latitudeSpan / 2, longitude: longitude - longitudeSpan / 2)
        let southEast = MapProjection.project(
            latitude: latitude - latitudeSpan / 2, longitude: longitude + longitudeSpan / 2)
        return MapViewport(
            minX: northWest.x, minY: northWest.y, width: southEast.x - northWest.x, height: southEast.y - northWest.y,
            viewWidth: viewWidth)
    }
}

/// MapFraming 算「搜索之后把镜头摆到哪里」：框住所有命中的地点，四周留白，范围太小时放大到一个看得清街区的跨度。
enum MapFraming {
    struct Region: Equatable, Sendable {
        let latitude: Double
        let longitude: Double
        let latitudeSpan: Double
        let longitudeSpan: Double
    }

    /// region 框住 `coordinates`；没有坐标返回 nil。`padding` 是外扩的比例，`minimumSpan` 是最小跨度（度）。
    /// `visibleTop` 与 `visibleBottom` 是屏幕上没被导航栏、气泡自身的高度、搜索栏与键盘挡住的那一段（占屏幕高度的比例，自上而下）：
    /// 框出来的范围会摆在这一段的正中，镜头相应拉远、往南挪，命中的地点才不会藏在遮挡后面。
    static func region(
        for coordinates: [(latitude: Double, longitude: Double)], padding: Double = 0.4, minimumSpan: Double = 0.02,
        visibleTop: Double = 0, visibleBottom: Double = 1
    ) -> Region? {
        guard let first = coordinates.first else { return nil }
        var south = first.latitude
        var north = first.latitude
        var west = first.longitude
        var east = first.longitude
        for coordinate in coordinates {
            south = min(south, coordinate.latitude)
            north = max(north, coordinate.latitude)
            west = min(west, coordinate.longitude)
            east = max(east, coordinate.longitude)
        }
        let top = min(0.8, max(0, visibleTop))
        let bottom = min(1, max(top + 0.2, visibleBottom))
        let latitudeSpan = max(minimumSpan, (north - south) * (1 + padding)) / (bottom - top)
        // 可见一段的中心离屏幕中心 ((top + bottom) / 2 - 0.5) 个屏高（向下为正）；目标要落在那里，镜头中心就得比目标偏南这么多。
        let latitude = (south + north) / 2 + ((top + bottom) / 2 - 0.5) * latitudeSpan
        return Region(
            latitude: latitude, longitude: (west + east) / 2, latitudeSpan: latitudeSpan,
            longitudeSpan: max(minimumSpan, (east - west) * (1 + padding)))
    }
}
