import Foundation
import Testing

@testable import ToolPlaces

struct PlacesQueryTests {
    private let places = Fixed.library().places

    @Test("切词：空白与全角空格都分隔，大小写保持原样")
    func termsSplitOnAnyWhitespace() {
        #expect(PlacesQuery.terms("  海边\u{3000}Sunset  日落 ") == ["海边", "Sunset", "日落"])
        #expect(PlacesQuery.terms("   ").isEmpty)
    }

    @Test(
        "时间的几种写法：年、年月、只有月份",
        arguments: [
            ("2024", 2024, nil), ("2024年", 2024, nil), ("2024年5月", 2024, 5), ("2024-05", 2024, 5),
            ("2024/5", 2024, 5), ("2024.12", 2024, 12), ("5月", nil, 5), ("05月", nil, 5), ("12月", nil, 12),
        ] as [(String, Int?, Int?)])
    func timeWords(text: String, year: Int?, month: Int?) {
        let query = PlacesQuery.parse(text, places: [])
        #expect(query.year == year)
        #expect(query.month == month)
        #expect(!query.needsServer)
    }

    @Test("不是时间的数字当作画面内容：1080、13 月、早于 1900 的年份", arguments: ["1080", "13月", "0月", "1899", "2024年13月", "月"])
    func notTimeWords(text: String) {
        let query = PlacesQuery.parse(text, places: [])
        #expect(query.year == nil)
        #expect(query.month == nil)
        #expect(query.semanticText == text)
    }

    @Test("类型与收藏的关键词")
    func kindsAndFavorites() {
        #expect(PlacesQuery.parse("视频", places: []).kind == .video)
        #expect(PlacesQuery.parse("Video", places: []).kind == .video)
        #expect(PlacesQuery.parse("影片", places: []).kind == .video)
        #expect(PlacesQuery.parse("照片", places: []).kind == .photo)
        #expect(PlacesQuery.parse("图片", places: []).kind == .photo)
        #expect(PlacesQuery.parse("PHOTOS", places: []).kind == .photo)
        #expect(PlacesQuery.parse("收藏", places: []).wantsFavorites)
        #expect(PlacesQuery.parse("我的收藏", places: []).wantsFavorites)
        #expect(!PlacesQuery.parse("视频", places: []).wantsFavorites)
    }

    @Test("地点词是名字、区或城市里的一段；认出来的词不会交给模型")
    func placeWords() {
        let query = PlacesQuery.parse("南山 示例公园", places: places)
        #expect(query.placeTerms == ["南山", "示例公园"])
        #expect(!query.needsServer)
        #expect(query.semanticText.isEmpty)
    }

    @Test("其余的词都是画面内容，保持原来的顺序交给模型")
    func semanticWords() {
        let query = PlacesQuery.parse("2025 海边 日落 视频", places: places)
        #expect(query.year == 2025)
        #expect(query.kind == .video)
        #expect(query.semanticText == "海边 日落")
        #expect(query.needsServer)
        #expect(query.termCount == 4)
        #expect(!query.isBlank)
    }

    @Test("空白的搜索词没有任何条件")
    func blank() {
        let query = PlacesQuery.parse("  \u{3000} ", places: places)
        #expect(query.isBlank)
        #expect(!query.needsServer)
    }

    @Test("几个条件要同时满足：时间、类型、收藏与地点")
    func acceptsNeedsEveryCondition() throws {
        let library = Fixed.library()
        let video = try #require(library.item(id: "103"))
        let photo = try #require(library.item(id: "101"))
        let park = library.place(id: video.placeID)
        let pier = library.place(id: "spot-pier")

        func accepts(_ text: String, _ item: MediaItem, in place: Place?, favorites: Set<String> = []) -> Bool {
            PlacesQuery.parse(text, places: library.places).accepts(item, place: place, favorites: favorites)
        }

        #expect(accepts("2026 视频", video, in: park))
        #expect(!accepts("2026 视频", photo, in: park))
        #expect(!accepts("2025", video, in: park))
        #expect(accepts("11月", video, in: park))
        #expect(!accepts("12月", video, in: park))
        #expect(!accepts("收藏", video, in: park))
        #expect(accepts("收藏", video, in: park, favorites: ["103"]))
        #expect(accepts("南山", video, in: park))
        #expect(!accepts("南山", video, in: pier))
        #expect(!accepts("南山", video, in: nil))
        #expect(accepts("深圳 南山 2026年11月 视频 收藏", video, in: park, favorites: ["103"]))
    }
}
