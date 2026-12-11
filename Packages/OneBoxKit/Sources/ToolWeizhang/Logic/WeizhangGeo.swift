import Foundation

/// WeizhangGeo 是坐标换算与静态地图接口的参数写法，口径与 Web `api.ts` 的 `locate`、`mapUrl` 一致。
public enum WeizhangGeo {
    /// mapPath 是静态地图图片的路径（`/api` 之后）：腾讯的 Key 与签名在服务器上，App 只带自己的登录凭据。
    public static let mapPath = "/weizhang/geo/map"
    public static let locatePath = "/weizhang/geo/locate"

    /// round6 把坐标取到六位小数（约 0.1 米，服务器也只认到这里）：同一个位置的地址一致，取过的地图才能复用缓存。
    static func round6(_ value: Double) -> Double { (value * 1e6).rounded() / 1e6 }

    /// text 写出取到六位小数的坐标，不带多余的零（`22.5402`、`114`），与浏览器的写法一致。
    static func text(_ value: Double) -> String {
        var text = String(format: "%.6f", round6(value))
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text == "-0" ? "0" : text
    }

    /// locateQuery 是 `GET /geo/locate` 的查询参数。
    public static func locateQuery(_ point: WeizhangLatLng, from system: WeizhangCoordinateSystem) -> [URLQueryItem] {
        [
            URLQueryItem(name: "lat", value: text(point.lat)),
            URLQueryItem(name: "lng", value: text(point.lng)),
            URLQueryItem(name: "from", value: system.rawValue),
        ]
    }

    /// mapQuery 是 `GET /geo/map` 的查询参数：`center` 是火星坐标，`width` 与 `height` 是图片的边长。
    public static func mapQuery(center: WeizhangLatLng, zoom: Int, width: Int, height: Int) -> [URLQueryItem] {
        [
            URLQueryItem(name: "lat", value: text(center.lat)),
            URLQueryItem(name: "lng", value: text(center.lng)),
            URLQueryItem(name: "zoom", value: String(zoom)),
            URLQueryItem(name: "w", value: String(width)),
            URLQueryItem(name: "h", value: String(height)),
        ]
    }
}
