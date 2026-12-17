import Testing

@testable import ToolPlaces

struct PlacesCopyTests {
    @Test("气泡、查看全部与年月按钮的朗读文字")
    func labels() {
        #expect(PlacesCopy.bubbleLabel(title: "示例公园 (南山区)", count: 5) == "示例公园 (南山区)，5 项")
        #expect(PlacesCopy.viewAllLabel(count: 3) == "查看全部，3 项")
        #expect(PlacesCopy.yearLabel(2026) == "2026 年")
        #expect(PlacesCopy.monthTitle(5) == "5 月")
        #expect(PlacesCopy.monthLabel(12) == "12 月")
    }

    @Test("网格里一格的朗读文字：视频多带一个时长")
    func cellLabels() throws {
        let library = Fixed.library()
        let photo = try #require(library.item(id: "101"))
        let video = try #require(library.item(id: "103"))
        #expect(PlacesCopy.cellLabel(item: photo, time: "今天 15:58") == "照片，今天 15:58")
        #expect(PlacesCopy.cellLabel(item: video, time: "11月2日 18:30") == "视频，0:12，11月2日 18:30")
    }

    @Test("命中段的说明：最多写前三段，多了带省略号；朗读文字列出每一段")
    func ranges() {
        let two = [MatchRange(start: 2, end: 5, score: 0.4), MatchRange(start: 8, end: 10.5, score: 0.3)]
        #expect(PlacesCopy.rangesCaption(two) == "0:02–0:05 · 0:08–0:10")
        #expect(PlacesCopy.rangesLabel(two) == "与搜索相符的片段：0:02 到 0:05、0:08 到 0:10")
        let five = (0..<5).map { MatchRange(start: Double($0 * 2), end: Double($0 * 2 + 1), score: 0.3) }
        #expect(PlacesCopy.rangesCaption(five) == "0:00–0:01 · 0:02–0:03 · 0:04–0:05 …")
    }
}
