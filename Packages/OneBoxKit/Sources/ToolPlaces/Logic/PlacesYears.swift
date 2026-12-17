import Foundation

/// PlacesYears 是照片列表顶部「按年看」的规则：一批条目跨了不止一个年份，才值得给年份按钮；
/// 只有一个年份时按钮没有可选的，整排不显示。年份按拍摄时间在 `calendar` 的时区里取，跨年的那一分钟不会算到别的年里。
enum PlacesYears {
    /// years 是一批条目里出现过的年份，新的在前。
    static func years(of items: [MediaItem], calendar: Calendar) -> [Int] {
        Set(items.map { calendar.component(.year, from: $0.takenAt) }).sorted(by: >)
    }

    /// filter 只留拍在 `year` 这一年的条目，顺序不变；`year` 为 nil 是全部。
    static func filter(_ items: [MediaItem], year: Int?, calendar: Calendar) -> [MediaItem] {
        guard let year else { return items }
        return items.filter { calendar.component(.year, from: $0.takenAt) == year }
    }

    /// offersFilter 说明这些年份值不值得显示年份按钮：至少两个年份才有得选。
    static func offersFilter(_ years: [Int]) -> Bool { years.count > 1 }

    /// resolve 在选中的年份已经不在这批条目里时退回「全部」：收藏列表里取消了某一年的最后一张，那一年的按钮就没了。
    static func resolve(_ selected: Int?, in years: [Int]) -> Int? {
        guard let selected, years.contains(selected) else { return nil }
        return selected
    }
}
