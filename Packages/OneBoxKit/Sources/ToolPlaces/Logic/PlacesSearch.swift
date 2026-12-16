import Foundation

/// PlacesSearch 是地图右下角搜索框的匹配规则：搜索词按空白切成几个词，每个词都要命中才算（「深圳 日落」是深圳的日落）。
/// 一个词命中的是地点名、区、城市、拍摄内容（`MediaItem.tags`）里的任何一个；「收藏」是特例，只看有没有点过爱心。
enum PlacesSearch {
    /// favoriteKeywords 是代表「点过爱心」的词。
    static let favoriteKeywords: Set<String> = ["收藏", "我的收藏"]

    /// terms 把搜索词切成小写的词，空白与全角空格都算分隔。
    static func terms(_ query: String) -> [String] {
        query.lowercased().split(whereSeparator: { $0.isWhitespace || $0 == "\u{3000}" }).map(String.init)
    }

    static func matches(item: MediaItem, place: Place, isFavorite: Bool, terms: [String]) -> Bool {
        terms.allSatisfy { term in
            if favoriteKeywords.contains(term) { return isFavorite }
            return [place.name, place.district, place.city].contains { $0.lowercased().contains(term) }
                || item.tags.contains { $0.lowercased().contains(term) }
        }
    }

    /// filter 从全部条目里挑出命中的，保持原来的顺序；空的搜索词不筛。
    static func filter(items: [MediaItem], library: PlacesLibrary, favorites: Set<String>, query: String) -> [MediaItem]
    {
        let terms = terms(query)
        guard !terms.isEmpty else { return items }
        return items.filter { item in
            guard let place = library.place(id: item.placeID) else { return false }
            return matches(item: item, place: place, isFavorite: favorites.contains(item.id), terms: terms)
        }
    }
}
