import Foundation

@testable import ToolPlaces

/// 测试里用的固定日历与「现在」：北京时间 2026-12-16 17:00，日期边界与时区无关。
enum Fixed {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .gmt
        return calendar
    }()

    static let now: Date = date(2026, 12, 16, 17, 0)

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
            ?? .distantPast
    }

    static func library() -> PlacesLibrary {
        PlacesLibrary.mock(now: now, calendar: calendar)
    }
}
