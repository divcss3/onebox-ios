import Foundation

/// MapPixel 是屏幕上的一个位置或一段位移，单位是点（与 Web 的 CSS 像素同口径），右和下为正。
public struct MapPixel: Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = MapPixel(x: 0, y: 0)
}

/// Mercator 是 Web 墨卡托的换算，口径与 Web 的 `components/map/mercator.ts` 逐项一致。
/// 点选位置的换算全靠这个口径，改它之前先对着真实的地图验证。
public enum Mercator {
    /// tileSize：静态地图和常见的网页地图一样用 256 点的瓦片，缩放级别 z 时整个世界宽 256 × 2^z 点。
    static let tileSize = 256.0
    /// maxLatitude 是 Web 墨卡托能表示的纬度上限，再往极点走，投影会飞到无穷远。
    static let maxLatitude = 85.0511287798

    private static func worldSize(_ zoom: Double) -> Double { tileSize * pow(2, zoom) }

    /// project 把经纬度换成缩放级别 `zoom` 时的世界像素坐标（左上角是原点）。
    public static func project(_ point: WeizhangLatLng, zoom: Double) -> MapPixel {
        let size = worldSize(zoom)
        let lat = min(maxLatitude, max(-maxLatitude, point.lat))
        let sine = sin(lat * .pi / 180)
        return MapPixel(
            x: (point.lng + 180) / 360 * size,
            y: (0.5 - log((1 + sine) / (1 - sine)) / (4 * .pi)) * size)
    }

    /// unproject 是 `project` 的逆运算。
    public static func unproject(_ pixel: MapPixel, zoom: Double) -> WeizhangLatLng {
        let size = worldSize(zoom)
        let turn = Double.pi - 2 * Double.pi * pixel.y / size
        return WeizhangLatLng(lat: atan(sinh(turn)) * 180 / .pi, lng: pixel.x / size * 360 - 180)
    }

    /// clampToWorld 把一个中心收进投影能表示、服务器也肯收的范围：纬度不超过墨卡托的上限，经度在 ±180 之内。
    public static func clampToWorld(_ point: WeizhangLatLng) -> WeizhangLatLng {
        WeizhangLatLng(
            lat: min(maxLatitude, max(-maxLatitude, point.lat)), lng: min(180, max(-180, point.lng)))
    }

    /// offset 是 `point` 在以 `center` 为中心的地图上相对中心偏了多少点。
    public static func offset(from center: WeizhangLatLng, to point: WeizhangLatLng, zoom: Double) -> MapPixel {
        let a = project(center, zoom: zoom)
        let b = project(point, zoom: zoom)
        return MapPixel(x: b.x - a.x, y: b.y - a.y)
    }

    /// shifted 是把地图中心移动 (dx, dy) 点之后的新中心：地图上点哪里，哪里就是 `shifted(center, 点击偏移)`。
    public static func shifted(_ center: WeizhangLatLng, dx: Double, dy: Double, zoom: Double) -> WeizhangLatLng {
        let origin = project(center, zoom: zoom)
        return unproject(MapPixel(x: origin.x + dx, y: origin.y + dy), zoom: zoom)
    }

    /// zoomedAround 是拖动和缩放的统一换算：起始时框内 `from` 处的那个地点，缩放到 `nextZoom` 之后要落在框内 `to` 处，求新的地图中心。
    /// `from`、`to` 是相对框中心的偏移（右和下为正）。
    /// 单指拖动是 `nextZoom` 等于 `zoom`、`from` 与 `to` 是手指的起止位置；双指捏合是两指的中点从 `from` 走到 `to`。
    /// `zoom`、`nextZoom` 可以是小数：手势进行中的缩放并不落在整级上。
    public static func zoomedAround(
        _ center: WeizhangLatLng, zoom: Double, from: MapPixel, to: MapPixel, nextZoom: Double
    ) -> WeizhangLatLng {
        // 世界像素坐标与 2^zoom 成正比，所以起始级别的坐标乘以 2^(差值) 就是新级别的坐标。
        let factor = pow(2, nextZoom - zoom)
        let origin = project(center, zoom: zoom)
        return unproject(
            MapPixel(x: (origin.x + from.x) * factor - to.x, y: (origin.y + from.y) * factor - to.y),
            zoom: nextZoom)
    }
}
