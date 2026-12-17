import Foundation
import Observation

/// PlaceGroup 是照片列表页要显示的东西：标题，加上条目从哪来；条目都是新的在前。
/// 它是导航路径上的值，所以只放可哈希的纯数据；条目本身到 `PlacesModel` 里按编号取。
struct PlaceGroup: Hashable, Identifiable, Sendable {
    /// Kind 说明条目是怎么来的，也就是进了列表之后它会不会变。
    enum Kind: Hashable, Sendable {
        /// bubble 是点开地图上的一个气泡：条目是点开那一刻气泡里的。
        case bubble
        /// searchResults 是搜索结果的「查看全部」：条目是点开那一刻命中的全部。
        case searchResults
        /// favorites 是右上角爱心打开的「我的收藏」：条目随爱心实时增减，`itemIDs` 不用。
        case favorites
    }

    let id: String
    let title: String
    let kind: Kind
    let itemIDs: [String]
}

/// PlacesRoute 是「地点」页在导航栈上推出来的页面。
enum PlacesRoute: Hashable {
    case group(PlaceGroup)
}

/// PlacesModel 是「地点」页的状态：模拟数据、搜索词、点过爱心的条目、蓝点要不要显示。全部在内存里，退出就清空，没有接口。
@MainActor @Observable
final class PlacesModel {
    /// bubbleGap 是两个气泡中心至少要隔多少点，近于它就合并：比气泡的宽度（约 82 点）稍大一点，缩放时气泡不会叠在一起。
    nonisolated static let bubbleGap: Double = 88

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

    // MARK: 气泡与列表

    func group(for cluster: PlaceCluster) -> PlaceGroup {
        PlaceGroup(
            id: cluster.id, title: PlaceTitle.title(for: cluster.placeIDs.compactMap { library.place(id: $0) }),
            kind: .bubble, itemIDs: cluster.itemIDs)
    }

    /// resultsGroup 是「查看全部」要打开的列表：当前搜索命中的全部条目，标题是搜索词。
    /// 没在搜索、或什么也没搜到时是 nil，右上角就没有「查看全部」。
    var resultsGroup: PlaceGroup? {
        guard isSearching else { return nil }
        let ids = matchingItems.map(\.id)
        guard !ids.isEmpty else { return nil }
        return PlaceGroup(
            id: "search:\(PlacesSearch.terms(query).joined(separator: " "))",
            title: query.trimmingCharacters(in: .whitespacesAndNewlines), kind: .searchResults, itemIDs: ids)
    }

    /// favoritesGroup 是右上角爱心打开的「我的收藏」。
    let favoritesGroup = PlaceGroup(id: "favorites", title: PlacesCopy.favorites, kind: .favorites, itemIDs: [])

    /// items 取一个分组里的条目（新的在前）：「我的收藏」读此刻点过爱心的，别的读分组里记着的那些。
    func items(in group: PlaceGroup) -> [MediaItem] {
        switch group.kind {
        case .favorites: library.items.filter { favorites.contains($0.id) }
        case .bubble, .searchResults: group.itemIDs.compactMap { library.item(id: $0) }
        }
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
