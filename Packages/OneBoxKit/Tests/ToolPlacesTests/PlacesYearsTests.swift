import Foundation
import Testing

@testable import ToolPlaces

struct PlacesYearsTests {
    private func item(_ id: String, _ date: Date) -> MediaItem {
        MediaItem(
            id: id, placeID: "p", kind: .photo, takenAt: date,
            scene: SceneSpec(kind: .street, seed: 1, aspect: 0.75), exif: ExifInfo.showcase)
    }

    private var sample: [MediaItem] {
        [
            item("a", Fixed.date(2026, 3, 1, 9, 0)),
            item("b", Fixed.date(2025, 12, 31, 23, 59)),
            item("c", Fixed.date(2026, 1, 1, 0, 0)),
            item("d", Fixed.date(2024, 6, 1, 12, 0)),
        ]
    }

    @Test("年份去重后新的在前，跨年的那一分钟按日历所在的时区算")
    func yearsAreDistinctNewestFirst() {
        #expect(PlacesYears.years(of: sample, calendar: Fixed.calendar) == [2026, 2025, 2024])
        #expect(PlacesYears.years(of: [], calendar: Fixed.calendar).isEmpty)
    }

    @Test("按年筛只留那一年拍的、顺序不变；不指定年份就是全部")
    func filterByYear() {
        let all = sample
        #expect(PlacesYears.filter(all, year: nil, calendar: Fixed.calendar).map(\.id) == ["a", "b", "c", "d"])
        #expect(PlacesYears.filter(all, year: 2026, calendar: Fixed.calendar).map(\.id) == ["a", "c"])
        #expect(PlacesYears.filter(all, year: 2025, calendar: Fixed.calendar).map(\.id) == ["b"])
        #expect(PlacesYears.filter(all, year: 2020, calendar: Fixed.calendar).isEmpty)
    }

    @Test("只有跨了不止一个年份才给年份按钮")
    func offersFilterOnlyForSeveralYears() {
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
}
