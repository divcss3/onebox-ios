import Foundation

/// MapDatum 管「照片与定位给的坐标」和「Apple 地图上该摆的坐标」不是同一套这件事。
///
/// 照片的 EXIF 与系统定位给的是 WGS-84（GPS 的原始坐标）。Apple 地图在中国大陆画的是高德的底图，用国测局加密过的 GCJ-02（火星坐标），
/// 两者在大陆相差几百米（深圳约 600 米）。MapKit 只替系统自己的定位蓝点换算，标注与镜头的坐标它不换：
/// 把 WGS-84 直接摆上去，气泡就落在离真实位置几百米远的地方。香港、澳门、台湾与境外的底图用 WGS-84，不能换。
/// 换算的算法与后端 `places/gcj.go` 一致；位置在不在大陆，按 `MapDatumOutline` 里的轮廓判断。
enum MapDatum {
    /// Coordinate 是一个纬度与经度（度）。
    typealias Coordinate = (latitude: Double, longitude: Double)

    /// mapCoordinate 是 WGS-84 的位置在 Apple 地图上该摆的坐标：大陆换成 GCJ-02，其余原样。
    static func mapCoordinate(latitude: Double, longitude: Double) -> Coordinate {
        guard isMainlandChina(latitude: latitude, longitude: longitude) else { return (latitude, longitude) }
        return gcj02(latitude: latitude, longitude: longitude)
    }

    static func mapCoordinate(of coordinate: PlacesCoordinate) -> PlacesCoordinate {
        let mapped = mapCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return PlacesCoordinate(latitude: mapped.latitude, longitude: mapped.longitude)
    }

    /// isMainlandChina 说明这个位置在 Apple 地图上用不用火星坐标。依次判断：不在中国的外框里不是；在香港或澳门里不是
    /// （深圳与它们只隔一条河，所以先排除）；落在补丁矩形里是；落在大陆轮廓里，或离轮廓不到 `edgeMargin` 也是。
    static func isMainlandChina(latitude: Double, longitude: Double) -> Bool {
        guard !isOutsideChinaBounds(latitude: latitude, longitude: longitude) else { return false }
        let outline = Self.outline
        if outline.hongKong.contains(where: { $0.contains(longitude: longitude, latitude: latitude) })
            || outline.macau.contains(where: { $0.contains(longitude: longitude, latitude: latitude) })
        {
            return false
        }
        if patches.contains(where: { $0.contains(latitude: latitude, longitude: longitude) }) { return true }
        if outline.mainland.contains(where: { $0.contains(longitude: longitude, latitude: latitude) }) { return true }
        return outline.mainland.contains { $0.isWithin(edgeMargin, longitude: longitude, latitude: latitude) }
    }

    /// gcj02 把 WGS-84 坐标按国测局的算法换成 GCJ-02；在算法适用的外框之外原样返回。
    static func gcj02(latitude: Double, longitude: Double) -> Coordinate {
        guard !isOutsideChinaBounds(latitude: latitude, longitude: longitude) else { return (latitude, longitude) }
        let x = longitude - 105
        let y = latitude - 35
        let radLat = latitude / 180 * Double.pi
        let sine = sin(radLat)
        let magic = 1 - eccentricity * sine * sine
        let root = magic.squareRoot()
        let latitudeScale = semiMajor * (1 - eccentricity) / (magic * root) * Double.pi
        let longitudeScale = semiMajor / root * cos(radLat) * Double.pi
        let dLat = latitudeOffset(x: x, y: y) * 180 / latitudeScale
        let dLng = longitudeOffset(x: x, y: y) * 180 / longitudeScale
        return (latitude + dLat, longitude + dLng)
    }

    // MARK: 算法

    private static let semiMajor = 6_378_245.0
    private static let eccentricity = 0.006693421622965943

    /// edgeMargin 与大陆轮廓的抽稀精度一样（0.05 度）：抽稀最多让海岸线挪动这么远，离轮廓这么近的点按大陆算，
    /// 沿海城市才不会被割到海里；代价是国界另一侧几公里内的地方也算大陆。
    private static let edgeMargin = 0.05

    /// isOutsideChinaBounds 是偏移算法适用的外框；框外两套坐标是同一个坐标。
    private static func isOutsideChinaBounds(latitude: Double, longitude: Double) -> Bool {
        longitude < 72.004 || longitude > 137.8347 || latitude < 0.8293 || latitude > 55.8271
    }

    private static func latitudeOffset(x: Double, y: Double) -> Double {
        let pi = Double.pi
        var result = -100 + 2 * x + 3 * y
        result += 0.2 * y * y + 0.1 * x * y + 0.2 * abs(x).squareRoot()
        result += (20 * sin(6 * x * pi) + 20 * sin(2 * x * pi)) * 2 / 3
        result += (20 * sin(y * pi) + 40 * sin(y / 3 * pi)) * 2 / 3
        result += (160 * sin(y / 12 * pi) + 320 * sin(y * pi / 30)) * 2 / 3
        return result
    }

    private static func longitudeOffset(x: Double, y: Double) -> Double {
        let pi = Double.pi
        var result = 300 + x + 2 * y
        result += 0.1 * x * x + 0.1 * x * y + 0.1 * abs(x).squareRoot()
        result += (20 * sin(6 * x * pi) + 20 * sin(2 * x * pi)) * 2 / 3
        result += (20 * sin(x * pi) + 40 * sin(x / 3 * pi)) * 2 / 3
        result += (150 * sin(x / 12 * pi) + 300 * sin(x / 30 * pi)) * 2 / 3
        return result
    }

    // MARK: 轮廓

    /// patches 补上轮廓里没有的地方，写成矩形：深圳一带的海湾与口岸，轮廓抽稀后会割掉一点陆地；
    /// 珠海的横琴岛与厦门岛（含鼓浪屿）在 1:50m 的国界里干脆没有。这几处都是照片多的城市。
    private static let patches = [
        Patch(west: 113.75, south: 22.45, east: 114.62, north: 22.95),
        Patch(west: 113.30, south: 22.00, east: 113.66, north: 22.45),
        Patch(west: 117.95, south: 24.38, east: 118.25, north: 24.65),
    ]

    private static let outline = Outline(
        mainland: polygons(in: MapDatumOutline.mainland), hongKong: polygons(in: MapDatumOutline.hongKong),
        macau: polygons(in: MapDatumOutline.macau))

    /// polygons 解析 `MapDatumOutline` 里的文字：每行是成对的「经度 纬度」，单独一行 `-` 隔开两个多边形。
    private static func polygons(in text: String) -> [Polygon] {
        var result: [Polygon] = []
        var numbers: [Double] = []
        func finish() {
            if let polygon = Polygon(points: numbers) { result.append(polygon) }
            numbers.removeAll(keepingCapacity: true)
        }
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "-" {
                finish()
            } else {
                numbers.append(contentsOf: trimmed.split(separator: " ").compactMap { Double($0) })
            }
        }
        finish()
        return result
    }
}

private struct Outline: Sendable {
    let mainland: [Polygon]
    let hongKong: [Polygon]
    let macau: [Polygon]
}

/// Patch 是一块矩形（度）。
private struct Patch: Sendable {
    let west: Double
    let south: Double
    let east: Double
    let north: Double

    func contains(latitude: Double, longitude: Double) -> Bool {
        longitude >= west && longitude <= east && latitude >= south && latitude <= north
    }
}

/// Polygon 是一个多边形（不带洞），带着外框，先用外框挡掉绝大多数不相干的点。
private struct Polygon: Sendable {
    /// points 依次排开经度、纬度、经度、纬度……
    private let points: [Double]
    private let west: Double
    private let south: Double
    private let east: Double
    private let north: Double

    /// init 不到三个点、或数不成对时返回 nil。
    init?(points: [Double]) {
        guard points.count >= 6, points.count.isMultiple(of: 2) else { return nil }
        var west = Double.infinity
        var south = Double.infinity
        var east = -Double.infinity
        var north = -Double.infinity
        for index in stride(from: 0, to: points.count, by: 2) {
            west = min(west, points[index])
            east = max(east, points[index])
            south = min(south, points[index + 1])
            north = max(north, points[index + 1])
        }
        self.points = points
        self.west = west
        self.south = south
        self.east = east
        self.north = north
    }

    /// contains 用射线法判断点在不在多边形里。
    func contains(longitude x: Double, latitude y: Double) -> Bool {
        guard x >= west, x <= east, y >= south, y <= north else { return false }
        var inside = false
        var previous = points.count / 2 - 1
        for current in 0..<(points.count / 2) {
            let xi = points[current * 2]
            let yi = points[current * 2 + 1]
            let xj = points[previous * 2]
            let yj = points[previous * 2 + 1]
            if (yi > y) != (yj > y), x < (xj - xi) * (y - yi) / (yj - yi) + xi { inside.toggle() }
            previous = current
        }
        return inside
    }

    /// isWithin 判断点离多边形的边有没有不到 `margin`（度，经纬度同等看待）。
    func isWithin(_ margin: Double, longitude x: Double, latitude y: Double) -> Bool {
        guard x >= west - margin, x <= east + margin, y >= south - margin, y <= north + margin else { return false }
        let limit = margin * margin
        var previous = points.count / 2 - 1
        for current in 0..<(points.count / 2) {
            let ax = points[previous * 2]
            let ay = points[previous * 2 + 1]
            let dx = points[current * 2] - ax
            let dy = points[current * 2 + 1] - ay
            previous = current
            let lengthSquared = dx * dx + dy * dy
            var along = 0.0
            if lengthSquared > 0 { along = min(1, max(0, ((x - ax) * dx + (y - ay) * dy) / lengthSquared)) }
            let px = x - (ax + along * dx)
            let py = y - (ay + along * dy)
            if px * px + py * py <= limit { return true }
        }
        return false
    }
}
