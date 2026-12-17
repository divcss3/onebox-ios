import Foundation
import Testing

@testable import ToolPlaces

struct PlacesFormatTests {
    @Test("视频时长写成分:秒，不满一分钟前面是 0:，超过一小时才带小时")
    func durations() {
        #expect(PlacesFormat.duration(15) == "0:15")
        #expect(PlacesFormat.duration(84) == "1:24")
        #expect(PlacesFormat.duration(605) == "10:05")
        #expect(PlacesFormat.duration(3723) == "1:02:03")
        #expect(PlacesFormat.duration(-3) == "0:00")
    }

    @Test("胶囊标题的时间：今天、昨天、一周内写星期，更早写日期，跨年带年份")
    func timeLabels() {
        let calendar = Fixed.calendar
        let now = Fixed.now  // 2026-12-16 周三
        #expect(PlacesFormat.timeLabel(Fixed.date(2026, 12, 16, 15, 58), now: now, calendar: calendar) == "今天 15:58")
        #expect(PlacesFormat.timeLabel(Fixed.date(2026, 12, 15, 9, 5), now: now, calendar: calendar) == "昨天 09:05")
        #expect(PlacesFormat.timeLabel(Fixed.date(2026, 12, 12, 18, 30), now: now, calendar: calendar) == "周六 18:30")
        #expect(PlacesFormat.timeLabel(Fixed.date(2026, 12, 10, 8, 0), now: now, calendar: calendar) == "周四 08:00")
        #expect(PlacesFormat.timeLabel(Fixed.date(2026, 12, 9, 8, 0), now: now, calendar: calendar) == "12月9日 08:00")
        #expect(
            PlacesFormat.timeLabel(Fixed.date(2025, 8, 2, 20, 15), now: now, calendar: calendar) == "2025年8月2日 20:15")
    }

    @Test("今天零点刚过与前一天深夜是两天，不看 24 小时")
    func dayBoundary() {
        let now = Fixed.date(2026, 12, 16, 0, 10)
        let late = Fixed.date(2026, 12, 15, 23, 50)
        #expect(PlacesFormat.timeLabel(late, now: now, calendar: Fixed.calendar) == "昨天 23:50")
    }

    @Test("EXIF 示例逐字对上设计稿的三段式")
    func showcaseRows() {
        let exif = ExifInfo.showcase
        #expect(exif.camera == "Apple iPhone 16 Pro Max")
        #expect(exif.format == "HEIF")
        #expect(PlacesFormat.lensLine(exif) == "超广角相机 — 13 mm ƒ2.2")
        #expect(exif.style == "标准")
        #expect(PlacesFormat.resolutionLine(exif) == "12 MP · 3024 × 4032 · 808 KB")
        #expect(PlacesFormat.parameters(exif).map(\.text) == ["ISO 4000", "25 mm", "0.6 ev", "ƒ2.2", "3.5 s"])
    }

    @Test("长曝光的快门前有小月亮，快门够快就没有")
    func moonOnLongExposure() {
        let long = ExifInfo.showcase
        #expect(PlacesFormat.parameters(long).last?.systemImage == "moon.fill")
        let quick = ExifInfo(
            camera: "x", format: "HEIF", lensName: "主相机", lensFocalLength: 24, aperture: 1.8, style: "标准", width: 3024,
            height: 4032, fileSizeKB: 1500, iso: 50, focalLength: 24, exposureBias: 0, shutter: 1.0 / 120)
        #expect(PlacesFormat.parameters(quick).last?.systemImage == nil)
        #expect(PlacesFormat.parameters(quick).map(\.text) == ["ISO 50", "24 mm", "0 ev", "ƒ1.8", "1/120 s"])
    }

    @Test("快门、曝光补偿与光圈的写法")
    func numbers() {
        #expect(PlacesFormat.shutter(0.5) == "1/2 s")
        #expect(PlacesFormat.shutter(1) == "1 s")
        #expect(PlacesFormat.shutter(2) == "2 s")
        #expect(PlacesFormat.shutter(1.0 / 1000) == "1/1000 s")
        #expect(PlacesFormat.trimmed(-0.3) == "-0.3")
        #expect(PlacesFormat.trimmed(-0.04) == "0")
        #expect(PlacesFormat.aperture(1.78) == "ƒ1.8")
    }

    @Test("文件大小不到 1 MB 写 KB，否则一位小数的 MB")
    func fileSizes() {
        #expect(PlacesFormat.fileSize(kb: 808) == "808 KB")
        #expect(PlacesFormat.fileSize(kb: 1024) == "1.0 MB")
        #expect(PlacesFormat.fileSize(kb: 2560) == "2.5 MB")
    }

    @Test("48 MP 取整数部分，与系统相册一致")
    func megapixels() {
        let big = ExifInfo(
            camera: "x", format: "HEIF", lensName: "主相机", lensFocalLength: 24, aperture: 1.8, style: "标准", width: 6048,
            height: 8064, fileSizeKB: 9000, iso: 50, focalLength: 24, exposureBias: 0, shutter: 1.0 / 120)
        #expect(big.megapixels == 48)
    }

    @Test("地图气泡左下角的数量：只有一项时不写，过大的收成 999+")
    func bubbleCount() {
        #expect(PlacesFormat.bubbleCount(0) == nil)
        #expect(PlacesFormat.bubbleCount(1) == nil)
        #expect(PlacesFormat.bubbleCount(2) == "2")
        #expect(PlacesFormat.bubbleCount(999) == "999")
        #expect(PlacesFormat.bubbleCount(1000) == "999+")
    }
}
