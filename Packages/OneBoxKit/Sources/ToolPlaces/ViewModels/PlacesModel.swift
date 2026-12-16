import Foundation
import Observation

/// PlaceGroup 是点开一个气泡之后网格页要显示的东西：标题，加上点开那一刻气泡里的条目（新的在前）。
/// 它是导航路径上的值，所以只放可哈希的纯数据；条目本身到 `PlacesModel` 里按编号取。
struct PlaceGroup: Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    let itemIDs: [String]
}

/// PlacesRoute 是「地点」页在导航栈上推出来的页面。
enum PlacesRoute: Hashable {
    case group(PlaceGroup)
}

/// PlacesModel 是「地点」页的状态：模拟数据、搜索词、点过爱心的条目、蓝点要不要显示。全部在内存里，退出就清空，没有接口。
@MainActor @Observable
final class PlacesModel {
    /// bubbleGap 是两个气泡中心至少要隔多少点，近于它就合并：比气泡的宽度（约 60 点）稍大一点，缩放时气泡不会叠在一起。
    nonisolated static let bubbleGap: Double = 64

    let library: PlacesLibrary
    let now: Date
    let calendar: Calendar

    /// query 是搜索框里的字，每个字符的变化都会实时筛地图上的气泡。
    var query = ""
    /// showsLocation 为真时地图上显示模拟的当前位置（蓝点）：点过一次「定位」按钮之后一直显示。
    var showsLocation = false
    private(set) var favorites: Set<String>

    init(library: PlacesLibrary? = nil, now: Date = .now, calendar: Calendar = .current) {
        let library = library ?? PlacesLibrary.mock(now: now, calendar: calendar)
        self.library = library
        self.now = now
        self.calendar = calendar
        favorites = library.defaultFavoriteIDs
    }

    // MARK: 搜索与聚合

    var isSearching: Bool { !PlacesSearch.terms(query).isEmpty }

    /// matchingItems 是当前搜索词命中的条目（新的在前）；没有搜索词就是全部。
    var matchingItems: [MediaItem] {
        PlacesSearch.filter(items: library.items, library: library, favorites: favorites, query: query)
    }

    /// clusters 按视野把命中的条目聚成气泡。
    func clusters(in viewport: MapViewport) -> [PlaceCluster] {
        let byPlace = Dictionary(grouping: matchingItems, by: \.placeID)
        let anchors = library.places.compactMap { place -> PlaceAnchor? in
            guard let items = byPlace[place.id] else { return nil }
            let point = MapProjection.project(latitude: place.latitude, longitude: place.longitude)
            return PlaceAnchor(placeID: place.id, x: point.x, y: point.y, items: items)
        }
        return PlaceClustering.clusters(anchors: anchors, minimumGap: Self.bubbleGap / viewport.pointsPerUnit)
    }

    /// framing 是框住全部命中地点的镜头；没有命中时是 nil。`visibleTop` 与 `visibleBottom` 见 `MapFraming.region`。
    func framing(visibleTop: Double = 0, visibleBottom: Double = 1) -> MapFraming.Region? {
        let placeIDs = Set(matchingItems.map(\.placeID))
        return MapFraming.region(
            for: library.places.filter { placeIDs.contains($0.id) }.map { ($0.latitude, $0.longitude) },
            visibleTop: visibleTop, visibleBottom: visibleBottom)
    }

    // MARK: 气泡与网格

    func group(for cluster: PlaceCluster) -> PlaceGroup {
        PlaceGroup(
            id: cluster.id, title: PlaceTitle.title(for: cluster.placeIDs.compactMap { library.place(id: $0) }),
            itemIDs: cluster.itemIDs)
    }

    /// items 取一个分组里的条目；`favoritesOnly` 为真时只留点过爱心的。
    func items(in group: PlaceGroup, favoritesOnly: Bool = false) -> [MediaItem] {
        group.itemIDs.compactMap { library.item(id: $0) }.filter { !favoritesOnly || favorites.contains($0.id) }
    }

    func item(id: String) -> MediaItem? { library.item(id: id) }

    func place(of item: MediaItem) -> Place? { library.place(id: item.placeID) }

    func coverItem(of cluster: PlaceCluster) -> MediaItem? { library.item(id: cluster.coverItemID) }

    // MARK: 收藏

    func isFavorite(_ id: String) -> Bool { favorites.contains(id) }

    func toggleFavorite(_ id: String) {
        if favorites.contains(id) { favorites.remove(id) } else { favorites.insert(id) }
    }

    // MARK: 文字

    func timeLabel(of item: MediaItem) -> String {
        PlacesFormat.timeLabel(item.takenAt, now: now, calendar: calendar)
    }
}
