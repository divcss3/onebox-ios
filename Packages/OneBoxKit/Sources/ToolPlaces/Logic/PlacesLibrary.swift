import Foundation

/// PlacesLibrary 是手机上读到的整座影像库：地点表与全部条目（新的在前）。
/// 它是一次 `GET /api/places/points` 换成的只读值，换新就整个替换（`PlacesModel.state`）；
/// 上万个条目的排序与建索引都在这里，所以调用方要放在主线程之外做（见 `PlacesModel.reload`）。
struct PlacesLibrary: Sendable {
    let places: [Place]
    /// items 是全部条目：拍摄时间新的在前，同一时刻按编号。
    let items: [MediaItem]
    /// itemsByPlace 是每个地点里的条目，顺序同 `items`。
    let itemsByPlace: [String: [MediaItem]]
    /// calendar 的时区是库里年、月所用的时区；条目上的时间标签也按它写，与拍摄时的当地时间一致。
    let calendar: Calendar
    let snapshot: Int
    let namesRev: Int
    /// pending 是服务器上还在排队起地名的格子数。
    let pending: Int
    /// namesError 非空是服务器起地名最近一次中断的原因（比如没配腾讯地图的 Key）；不影响浏览。
    let namesError: String

    private let placesByID: [String: Place]
    private let itemsByID: [String: MediaItem]

    static let empty = PlacesLibrary(
        wire: PointsWire(snapshot: 0, tzOffset: 0, namesRev: 0, pending: 0, namesError: "", spots: [], points: []))

    /// init 把接口返回的两张表合成一座库：地点下标对不上、行不够长、时间为 0 的行直接略过（服务器不会给，但不能因为一行坏数据崩掉）。
    init(wire: PointsWire) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: wire.tzOffset) ?? .current
        self.calendar = calendar
        snapshot = wire.snapshot
        namesRev = wire.namesRev
        pending = wire.pending
        namesError = wire.namesError

        let places = wire.spots.map {
            Place(id: $0.id, name: $0.name, district: $0.district, city: $0.city, latitude: $0.lat, longitude: $0.lng)
        }
        var items: [MediaItem] = []
        items.reserveCapacity(wire.points.count)
        for row in wire.points {
            guard row.count >= PointRow.count, row[PointRow.takenAt] > 0,
                let id = Int(exactly: row[PointRow.id]), let spot = Int(exactly: row[PointRow.spot]),
                let revision = Int(exactly: row[PointRow.revision]), places.indices.contains(spot)
            else { continue }
            let takenAt = Date(timeIntervalSince1970: row[PointRow.takenAt])
            let parts = calendar.dateComponents([.year, .month], from: takenAt)
            let duration = Int(exactly: row[PointRow.duration].rounded()) ?? 0
            items.append(
                MediaItem(
                    id: String(id), placeID: places[spot].id,
                    kind: row[PointRow.isVideo] == 1 ? .video(duration: max(duration, 0)) : .photo,
                    takenAt: takenAt, year: parts.year ?? 0, month: parts.month ?? 0,
                    aspect: Self.aspect(width: row[PointRow.width], height: row[PointRow.height]),
                    revision: revision))
        }
        items.sort { ($0.takenAt, $0.id) > ($1.takenAt, $1.id) }
        self.places = places
        self.items = items
        itemsByPlace = Dictionary(grouping: items, by: \.placeID)
        placesByID = Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        itemsByID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func place(id: String) -> Place? { placesByID[id] }

    func item(id: String) -> MediaItem? { itemsByID[id] }

    /// aspect 是宽 ÷ 高；服务器没给尺寸时按常见的 4:3 横拍算，极端的长宽比收进 1:4 到 4:1，详情页的几何就不会算出离谱的大小。
    static func aspect(width: Double, height: Double) -> Double {
        guard width > 0, height > 0 else { return 4.0 / 3.0 }
        return min(max(width / height, 0.25), 4)
    }
}
