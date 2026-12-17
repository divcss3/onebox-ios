import Foundation
import Testing

@testable import ToolPlaces

struct PlacesYearsTests {
    private func item(_ id: String, year: Int, month: Int) -> MediaItem {
        MediaItem(
            id: id, placeID: "p", kind: .photo, takenAt: Fixed.date(year, month, 1, 12, 0), year: year, month: month,
            aspect: 4.0 / 3.0, revision: 1)
    }

    private var sample: [MediaItem] {
        [
            item("a", year: 2026, month: 3),
            item("b", year: 2025, month: 12),
            item("c", year: 2026, month: 1),
            item("d", year: 2024, month: 6),
            item("e", year: 2026, month: 3),
        ]
    }

    @Test("年份去重后新的在前")
    func yearsAreDistinctNewestFirst() {
        #expect(PlacesYears.years(of: sample) == [2026, 2025, 2024])
        #expect(PlacesYears.years(of: []).isEmpty)
    }

    @Test("某一年里出现过的月份，去重后新的在前；别的年份的月份不算")
    func monthsOfOneYear() {
        #expect(PlacesYears.months(of: sample, in: 2026) == [3, 1])
        #expect(PlacesYears.months(of: sample, in: 2025) == [12])
        #expect(PlacesYears.months(of: sample, in: 2020).isEmpty)
    }

    @Test("按年、按月筛只留那段时间拍的、顺序不变；都不指定就是全部")
    func filterByYearAndMonth() {
        let all = sample
        #expect(PlacesYears.filter(all, year: nil).map(\.id) == ["a", "b", "c", "d", "e"])
        #expect(PlacesYears.filter(all, year: 2026).map(\.id) == ["a", "c", "e"])
        #expect(PlacesYears.filter(all, year: 2026, month: 3).map(\.id) == ["a", "e"])
        #expect(PlacesYears.filter(all, year: 2025, month: 3).isEmpty)
        #expect(PlacesYears.filter(all, year: 2020).isEmpty)
        #expect(PlacesYears.filter(all, year: nil, month: 12).map(\.id) == ["b"])
    }

    @Test("只有跨了不止一个年份（月份）才给按钮")
    func offersFilterOnlyForSeveralValues() {
        #expect(!PlacesYears.offersFilter([]))
        #expect(!PlacesYears.offersFilter([2026]))
        #expect(PlacesYears.offersFilter([2026, 2025]))
    }

    @Test("选中的年份已不在这批条目里（比如取消了那一年最后一张收藏），就退回「全部」")
    func selectionFallsBackToAll() {
        #expect(PlacesYears.resolve(nil, in: [2026, 2025]) == nil)
        #expect(PlacesYears.resolve(2025, in: [2026, 2025]) == 2025)
        #expect(PlacesYears.resolve(2024, in: [2026, 2025]) == nil)
        #expect(PlacesYears.resolve(2026, in: []) == nil)
    }

    @Test("小库里：年份是 2026 与 2025，按年筛的数量与搜索一致")
    func fixedLibrary() {
        let items = Fixed.library().items
        #expect(PlacesYears.years(of: items) == [2026, 2025])
        #expect(PlacesYears.filter(items, year: 2026).count == 8)
        #expect(PlacesYears.filter(items, year: 2025).count == 5)
        #expect(PlacesYears.filter(items, year: 2026, month: 12).map(\.id) == ["101", "102", "104", "107"])
    }
}
