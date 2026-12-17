import Foundation

/// PlacesYears 是照片列表顶部「按年、按月看」的规则：一批条目跨了不止一个年份，才值得给年份按钮；
/// 选了一个年份之后，这一年里出现过不止一个月份，才再给月份按钮；只有一个可选时按钮没有意义，整排不显示。
/// 年月是读到影像库时按库里记的时区（`tz_offset`）在手机上算好、存在条目上的（`MediaItem.year`、`month`），与服务器筛年月的口径一致，跨年那一分钟不会算到别的年里。
enum PlacesYears {
    /// years 是一批条目里出现过的年份，新的在前。
    static func years(of items: [MediaItem]) -> [Int] {
        Set(items.map(\.year)).sorted(by: >)
    }

    /// months 是一批条目在 `year` 这一年里出现过的月份，新的在前。
    static func months(of items: [MediaItem], in year: Int) -> [Int] {
        Set(items.lazy.filter { $0.year == year }.map(\.month)).sorted(by: >)
    }

    /// filter 只留拍在 `year` 年（`month` 月）的条目，顺序不变；两个都是 nil 是全部。
    static func filter(_ items: [MediaItem], year: Int?, month: Int? = nil) -> [MediaItem] {
        guard year != nil || month != nil else { return items }
        return items.filter { item in
            (year == nil || item.year == year) && (month == nil || item.month == month)
        }
    }

    /// offersFilter 说明这些年份（或月份）值不值得显示按钮：至少两个才有得选。
    static func offersFilter(_ values: [Int]) -> Bool { values.count > 1 }

    /// resolve 在选中的年份（或月份）已经不在这批条目里时退回「全部」：收藏列表里取消了某一年的最后一张，那一年的按钮就没了。
    static func resolve(_ selected: Int?, in values: [Int]) -> Int? {
        guard let selected, values.contains(selected) else { return nil }
        return selected
    }
}
