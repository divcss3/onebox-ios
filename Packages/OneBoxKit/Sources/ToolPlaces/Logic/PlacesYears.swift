import Foundation

/// PlacesYears 是照片列表底部「按年看」的规则：一批条目跨了不止一个年份，才值得给年份按钮；只有一个年份时按钮没有意义，整排不显示。
/// 列表只按年份分，不按月份分。年份是读到影像库时按库里记的时区（`tz_offset`）在手机上算好、存在条目上的（`MediaItem.year`），
/// 与服务器筛年份的口径一致，跨年那一分钟不会算到别的年里。
enum PlacesYears {
    /// years 是一批条目里出现过的年份，新的在前。
    static func years(of items: [MediaItem]) -> [Int] {
        Set(items.map(\.year)).sorted(by: >)
    }

    /// filter 只留拍在 `year` 年的条目，顺序不变；`year` 是 nil 是全部。
    static func filter(_ items: [MediaItem], year: Int?) -> [MediaItem] {
        guard let year else { return items }
        return items.filter { $0.year == year }
    }

    /// offersFilter 说明这些年份值不值得显示按钮：至少两个才有得选。
    static func offersFilter(_ years: [Int]) -> Bool { years.count > 1 }

    /// resolve 在选中的年份已经不在这批条目里时退回「全部」：收藏列表里取消了某一年的最后一张，那一年的按钮就没了。
    static func resolve(_ selected: Int?, in years: [Int]) -> Int? {
        guard let selected, years.contains(selected) else { return nil }
        return selected
    }
}
