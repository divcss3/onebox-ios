import Foundation

/// MapProjection 是 Apple 地图用的球面墨卡托投影，把经纬度投到 [0, 1] × [0, 1] 的单位方块上（x 向东、y 向南）。
/// 聚合要在「屏幕上离得多近」的口径里算距离：墨卡托是保角的，投影后两点的距离与屏幕上的距离成固定比例，
/// 不必逐个换成屏幕坐标；这份算术与 MapKit 的 `MKMapPoint`（只差一个 2^28 的倍数）一致，所以不依赖 MapKit，在任何平台上都能单测。
enum MapProjection {
    static func project(latitude: Double, longitude: Double) -> (x: Double, y: Double) {
        let clamped = min(max(latitude, -85.05112878), 85.05112878) * .pi / 180
        let x = (longitude + 180) / 360
        let y = 0.5 - log(tan(.pi / 4 + clamped / 2)) / (2 * .pi)
        return (x, y)
    }

    static func coordinate(x: Double, y: Double) -> (latitude: Double, longitude: Double) {
        let latitude = (2 * atan(exp((0.5 - y) * 2 * .pi)) - .pi / 2) * 180 / .pi
        return (latitude, x * 360 - 180)
    }
}

/// PlaceAnchor 是聚合的输入：一个地点在投影平面上的位置，加上它此刻要显示的条目（新的在前，已经按搜索词筛过）。
struct PlaceAnchor: Sendable {
    let placeID: String
    let x: Double
    let y: Double
    let items: [MediaItem]
}

/// PlaceCluster 是地图上的一个气泡：一个或几个靠得很近的地点合在一起。
struct PlaceCluster: Identifiable, Hashable, Sendable {
    /// id 由成员地点的 id 排序拼成：缩放时成员没变的气泡保持同一个身份，不会闪一下再出现。
    let id: String
    let placeIDs: [String]
    /// itemIDs 是全部条目，新的在前。
    let itemIDs: [String]
    let latitude: Double
    let longitude: Double

    var count: Int { itemIDs.count }

    /// coverItemID 是气泡上显示的缩略图：最新的那一张。
    var coverItemID: String { itemIDs[0] }
}

/// PlaceClustering 把靠得近的地点并成一个气泡，缩小地图时相邻点位合并、放大时又分开。
enum PlaceClustering {
    /// clusters 做一次贪心聚合：条目多的地点先当团长，把距离不到 `minimumGap`（投影平面上的长度）的地点都收进来；
    /// 气泡落在成员按条目数加权的重心上。没有条目的地点不出现。结果只取决于输入，与输入的顺序无关。
    static func clusters(anchors: [PlaceAnchor], minimumGap: Double) -> [PlaceCluster] {
        var pending = anchors.filter { !$0.items.isEmpty }.sorted {
            $0.items.count != $1.items.count ? $0.items.count > $1.items.count : $0.placeID < $1.placeID
        }
        var result: [PlaceCluster] = []
        while !pending.isEmpty {
            let leader = pending.removeFirst()
            var members = [leader]
            pending.removeAll { other in
                let dx = other.x - leader.x
                let dy = other.y - leader.y
                guard (dx * dx + dy * dy).squareRoot() < minimumGap else { return false }
                members.append(other)
                return true
            }
            result.append(cluster(of: members))
        }
        return result
    }

    private static func cluster(of members: [PlaceAnchor]) -> PlaceCluster {
        let weight = Double(members.reduce(0) { $0 + $1.items.count })
        let x = members.reduce(0) { $0 + $1.x * Double($1.items.count) } / weight
        let y = members.reduce(0) { $0 + $1.y * Double($1.items.count) } / weight
        let position = MapProjection.coordinate(x: x, y: y)
        let items = members.flatMap(\.items).sorted { ($0.takenAt, $0.id) > ($1.takenAt, $1.id) }
        let ids = members.map(\.placeID).sorted()
        return PlaceCluster(
            id: ids.joined(separator: "+"), placeIDs: ids, itemIDs: items.map(\.id), latitude: position.latitude,
            longitude: position.longitude)
    }
}

/// PlaceTitle 给一个气泡起打开网格页时的标题。
enum PlaceTitle {
    /// title：单个地点就是它的全名；几个地点同在一个区，写区名；同在一座城市，写城市名；跨城市的写前两座，多了加「等 N 座城市」。
    /// 名字还没起好的地点没有区与城市可写，只数起好了的；一个也没有就是「未命名地点」。
    static func title(for places: [Place]) -> String {
        guard let first = places.first else { return "" }
        if places.count == 1 { return first.title }
        let named = places.filter { !$0.city.isEmpty }
        guard let lead = named.first else { return PlacesCopy.unnamedPlace }
        if Set(named.map { "\($0.city)/\($0.district)" }).count == 1, !lead.district.isEmpty { return lead.district }
        let cities = named.map(\.city).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        if cities.count == 1 { return cities[0] }
        if cities.count <= 2 { return cities.joined(separator: "、") }
        return "\(cities.prefix(2).joined(separator: "、"))等 \(cities.count) 座城市"
    }
}
