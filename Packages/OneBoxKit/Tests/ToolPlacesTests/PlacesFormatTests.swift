import Foundation
import Testing

@testable import ToolPlaces

struct PlacesFormatTests {
    private func exif(
        camera: String = "Apple iPhone 16 Pro Max", format: String = "HEIC", lens: String = "",
        aperture: Double? = 1.78, shutter: Double? = 1.0 / 120, iso: Int? = 80, focalLength: Double? = 6.765,
        focalLength35: Double? = 24, exposureBias: Double? = 0, width: Int = 4032, height: Int = 3024,
        fileSize: Int64 = 2_516_582
    ) -> ExifInfo {
        ExifInfo(
            camera: camera, format: format, lens: lens, aperture: aperture, shutter: shutter, iso: iso,
            focalLength: focalLength, focalLength35: focalLength35, exposureBias: exposureBias, width: width,
            height: height, fileSize: fileSize)
    }

    @Test("视频时长写成分:秒，不满一分钟前面是 0:，超过一小时才带小时")
    func durations() {
        #expect(PlacesFormat.duration(15) == "0:15")
        #expect(PlacesFormat.duration(84) == "1:24")
        #expect(PlacesFormat.duration(605) == "10:05")
        #expect(PlacesFormat.duration(3723) == "1:02:03")
        #expect(PlacesFormat.duration(-3) == "0:00")
    }

    @Test("播放进度的时间：带小数的秒数向下取整，读不出来的当 0")
    func playbackTimes() {
        #expect(PlacesFormat.playbackTime(5.9) == "0:05")
        #expect(PlacesFormat.playbackTime(84.2) == "1:24")
        #expect(PlacesFormat.playbackTime(.nan) == "0:00")
        #expect(PlacesFormat.playbackTime(.infinity) == "0:00")
    }

    @Test("胶囊标题的时间：今天、昨天、一周内写星期，更早写日期，跨年带年份")
    func timeLabels() {
        let calendar = Fixed.calendar
        let now = Fixed.now  // 2026-12-17 周四
        #expect(PlacesFormat.timeLabel(Fixed.date(2026, 12, 17, 15, 58), now: now, calendar: calendar) == "今天 15:58")
        #expect(PlacesFormat.timeLabel(Fixed.date(2026, 12, 16, 9, 5), now: now, calendar: calendar) == "昨天 09:05")
        #expect(PlacesFormat.timeLabel(Fixed.date(2026, 12, 15, 9, 5), now: now, calendar: calendar) == "周二 09:05")
        #expect(PlacesFormat.timeLabel(Fixed.date(2026, 12, 12, 18, 30), now: now, calendar: calendar) == "周六 18:30")
        #expect(PlacesFormat.timeLabel(Fixed.date(2026, 12, 11, 8, 0), now: now, calendar: calendar) == "周五 08:00")
        #expect(PlacesFormat.timeLabel(Fixed.date(2026, 12, 10, 8, 0), now: now, calendar: calendar) == "12月10日 08:00")
        #expect(
            PlacesFormat.timeLabel(Fixed.date(2025, 8, 2, 20, 15), now: now, calendar: calendar) == "2025年8月2日 20:15")
    }

    @Test("今天零点刚过与前一天深夜是两天，不看 24 小时")
    func dayBoundary() {
        let now = Fixed.date(2026, 12, 17, 0, 10)
        let late = Fixed.date(2026, 12, 16, 23, 50)
        #expect(PlacesFormat.timeLabel(late, now: now, calendar: Fixed.calendar) == "昨天 23:50")
    }

    @Test("EXIF 卡片的三段：镜头、像素与大小、底部五格参数")
    func cardRows() {
        let info = exif(lens: "iPhone 16 Pro Max back camera 6.765mm f/1.78")
        #expect(PlacesFormat.lensLine(info) == "iPhone 16 Pro Max back camera 6.765mm f/1.78")
        #expect(PlacesFormat.resolutionLine(info) == "12 MP · 4032 × 3024 · 2.4 MB")
        #expect(PlacesFormat.parameters(info).map(\.text) == ["ISO 80", "24 mm", "0 ev", "ƒ1.8", "1/120 s"])
    }

    @Test("镜头型号没写时用焦距与光圈凑一句，两样都没有就不画这一行")
    func lensLineFallsBack() {
        #expect(PlacesFormat.lensLine(exif()) == "24 mm ƒ1.8")
        #expect(PlacesFormat.lensLine(exif(aperture: nil)) == "24 mm")
        #expect(PlacesFormat.lensLine(exif(aperture: nil, focalLength: nil, focalLength35: nil)) == nil)
        #expect(PlacesFormat.lensLine(exif(focalLength35: nil)) == "6.8 mm ƒ1.8")
    }

    @Test("读不到的项直接省掉：没有像素就只剩大小，什么也没有就是 nil")
    func resolutionLineSkipsMissingParts() {
        #expect(PlacesFormat.resolutionLine(exif(width: 0, height: 0)) == "2.4 MB")
        #expect(PlacesFormat.resolutionLine(exif(fileSize: 0)) == "12 MP · 4032 × 3024")
        #expect(PlacesFormat.resolutionLine(exif(width: 0, height: 0, fileSize: 0)) == nil)
    }

    @Test("设备没写的参数那一格是「—」；五样都没有时整行不画")
    func missingParameters() {
        let partial = exif(
            aperture: nil, shutter: nil, iso: 100, focalLength: nil, focalLength35: nil, exposureBias: nil)
        #expect(PlacesFormat.parameters(partial).map(\.text) == ["ISO 100", "—", "—", "—", "—"])
        let none = exif(aperture: nil, shutter: nil, iso: nil, focalLength: nil, focalLength35: nil, exposureBias: nil)
        #expect(PlacesFormat.parameters(none).isEmpty)
    }

    @Test("长曝光的快门前有小月亮，快门够快就没有")
    func moonOnLongExposure() {
        let long = exif(shutter: 3.5)
        #expect(long.isLongExposure)
        #expect(PlacesFormat.parameters(long).last == ExposureParameter(text: "3.5 s", systemImage: "moon.fill"))
        let quick = exif(shutter: 1.0 / 120)
        #expect(!quick.isLongExposure)
        #expect(PlacesFormat.parameters(quick).last?.systemImage == nil)
    }

    @Test("快门、曝光补偿与光圈的写法")
    func numbers() {
        #expect(PlacesFormat.shutter(0.5) == "1/2 s")
        #expect(PlacesFormat.shutter(1) == "1 s")
        #expect(PlacesFormat.shutter(2) == "2 s")
        #expect(PlacesFormat.shutter(1.0 / 1000) == "1/1000 s")
        #expect(PlacesFormat.shutter(0) == "—")
        #expect(PlacesFormat.trimmed(-0.3) == "-0.3")
        #expect(PlacesFormat.trimmed(-0.04) == "0")
        #expect(PlacesFormat.aperture(1.78) == "ƒ1.8")
    }

    @Test("文件大小不到 1 MB 写 KB，不到 1 GB 写一位小数的 MB，再大写 GB")
    func fileSizes() {
        #expect(PlacesFormat.fileSize(bytes: 0) == "0 KB")
        #expect(PlacesFormat.fileSize(bytes: 808 * 1024) == "808 KB")
        #expect(PlacesFormat.fileSize(bytes: 1024 * 1024) == "1.0 MB")
        #expect(PlacesFormat.fileSize(bytes: 2560 * 1024) == "2.5 MB")
        #expect(PlacesFormat.fileSize(bytes: 1_610_612_736) == "1.5 GB")
    }

    @Test("48 MP 取整数部分，与系统相册一致；视频与读不出来的是 0")
    func megapixels() {
        #expect(exif(width: 6048, height: 8064).megapixels == 48)
        #expect(exif(width: 0, height: 0).megapixels == 0)
    }

    @Test("参数行的焦距优先用等效焦距")
    func displayFocalLength() {
        #expect(exif(focalLength: 6.765, focalLength35: 24).displayFocalLength == 24)
        #expect(exif(focalLength: 6.765, focalLength35: nil).displayFocalLength == 6.765)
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
