import Foundation
import Testing

@testable import ToolPlaces

struct PlacesSearchTests {
    private let library = Fixed.library()

    private func names(_ query: String, favorites: Set<String>? = nil) -> Set<String> {
        let found = PlacesSearch.filter(
            items: library.items, library: library, favorites: favorites ?? library.defaultFavoriteIDs, query: query)
        return Set(found.compactMap { library.place(id: $0.placeID)?.name })
    }

    @Test("空的搜索词不筛，全是空白也不筛")
    func emptyQuery() {
        for query in ["", "   ", "\u{3000}"] {
            let found = PlacesSearch.filter(items: library.items, library: library, favorites: [], query: query)
            #expect(found.count == library.items.count)
        }
    }

    @Test("地点名、区和城市都能搜到")
    func placeFields() {
        #expect(names("凤凰") == ["凤凰英荟城"])
        #expect(names("光明区") == ["凤凰英荟城", "光明农场大观园", "虹桥公园"])
        #expect(names("东京") == ["浅草寺", "涩谷十字路口"])
    }

    @Test("拍摄内容能搜到：日落、咖啡、视频")
    func contentTags() {
        #expect(names("日落").contains("深圳湾公园"))
        #expect(names("咖啡").contains("凤凰英荟城"))
        let videos = PlacesSearch.filter(items: library.items, library: library, favorites: [], query: "视频")
        #expect(!videos.isEmpty && videos.allSatisfy { $0.kind.isVideo })
    }

    @Test("多个词要同时命中：深圳的日落不含东京的日落")
    func allTermsMustMatch() {
        let found = PlacesSearch.filter(items: library.items, library: library, favorites: [], query: "深圳 日落")
        #expect(!found.isEmpty)
        #expect(found.allSatisfy { library.place(id: $0.placeID)?.city == "深圳" && $0.scene.kind == .sunset })
    }

    @Test("收藏只看有没有点过爱心，并且随爱心实时变化")
    func favoritesKeyword() throws {
        let first = try #require(library.items.first)
        #expect(names("收藏", favorites: []).isEmpty)
        #expect(names("收藏", favorites: [first.id]) == ["凤凰英荟城"])
        #expect(names("我的收藏", favorites: [first.id]) == ["凤凰英荟城"])
        let both = PlacesSearch.filter(items: library.items, library: library, favorites: [first.id], query: "收藏 东京")
        #expect(both.isEmpty)
    }

    @Test("大小写不敏感，无关的词什么也搜不到")
    func caseAndMisses() {
        #expect(PlacesSearch.terms("Shibuya  日落\u{3000}") == ["shibuya", "日落"])
        #expect(names("不存在的地方").isEmpty)
    }

    @Test("真实数据里默认收藏跨好几个地点：搜「收藏」时地图上不是空的")
    func defaultFavoritesSpreadAcrossPlaces() {
        #expect(names("收藏").count >= 8)
    }
}
