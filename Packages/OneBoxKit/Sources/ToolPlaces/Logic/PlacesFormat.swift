import Foundation

/// ExposureParameter 是 EXIF 卡片底部参数行里的一格：一段文字，快门那一格在长曝光时前面多一枚小月亮。
struct ExposureParameter: Hashable, Sendable {
    let text: String
    let systemImage: String?
}

/// PlacesFormat 把时间、时长与 EXIF 读数写成页面上的文字，写法照 iOS 系统相册：
/// 中点分隔、`×` 连接宽高、焦距与曝光补偿带单位、光圈用 `ƒ`。
enum PlacesFormat {
    /// duration 把秒数写成视频缩略图角上的时长：`0:15`、`1:24`，超过一小时是 `1:02:03`。
    static func duration(_ seconds: Int) -> String {
        let seconds = max(0, seconds)
        let hours = seconds / 3600
        let minutes = seconds % 3600 / 60
        let rest = seconds % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, rest) }
        return String(format: "%d:%02d", minutes, rest)
    }

    /// timeLabel 是详情页胶囊标题的第二行：今天与昨天写「今天 15:58」，一周内写星期，更早写日期，跨年才带年份。
    /// `now` 由调用方传入，日期的边界才能在测试里固定。
    static func timeLabel(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let clock = String(
            format: "%02d:%02d", calendar.component(.hour, from: date), calendar.component(.minute, from: date))
        let days =
            calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day
            ?? 0
        switch days {
        case 0: return "今天 \(clock)"
        case 1: return "昨天 \(clock)"
        case 2...6:
            let names = ["日", "一", "二", "三", "四", "五", "六"]
            return "周\(names[calendar.component(.weekday, from: date) - 1]) \(clock)"
        default:
            let month = calendar.component(.month, from: date)
            let day = calendar.component(.day, from: date)
            if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
                return "\(month)月\(day)日 \(clock)"
            }
            return "\(calendar.component(.year, from: date))年\(month)月\(day)日 \(clock)"
        }
    }

    /// lensLine 是 EXIF 卡片第二行左边的镜头规格：「超广角相机 — 13 mm ƒ2.2」，破折号两侧各有一个空格。
    static func lensLine(_ exif: ExifInfo) -> String {
        "\(exif.lensName) — \(exif.lensFocalLength) mm \(aperture(exif.aperture))"
    }

    /// resolutionLine 是镜头规格下面那一行：像素、分辨率、文件大小，用中点隔开。
    static func resolutionLine(_ exif: ExifInfo) -> String {
        "\(exif.megapixels) MP · \(exif.width) × \(exif.height) · \(fileSize(kb: exif.fileSizeKB))"
    }

    /// fileSize 不到 1 MB 写 KB，否则写一位小数的 MB。
    static func fileSize(kb: Int) -> String {
        if kb < 1024 { return "\(kb) KB" }
        return String(format: "%.1f MB", Double(kb) / 1024)
    }

    /// parameters 是 EXIF 卡片底部水平均分的五格：ISO、焦距、曝光补偿、光圈、快门。
    static func parameters(_ exif: ExifInfo) -> [ExposureParameter] {
        [
            ExposureParameter(text: "ISO \(exif.iso)", systemImage: nil),
            ExposureParameter(text: "\(exif.focalLength) mm", systemImage: nil),
            ExposureParameter(text: "\(trimmed(exif.exposureBias)) ev", systemImage: nil),
            ExposureParameter(text: aperture(exif.aperture), systemImage: nil),
            ExposureParameter(text: shutter(exif.shutter), systemImage: exif.isLongExposure ? "moon.fill" : nil),
        ]
    }

    /// aperture 写成「ƒ2.2」。
    static func aperture(_ value: Double) -> String {
        "ƒ\(trimmed(value))"
    }

    /// shutter 不到 1 秒写成分数「1/120 s」，1 秒以上写成「3.5 s」。
    static func shutter(_ seconds: Double) -> String {
        if seconds < 1 { return "1/\(Int((1 / seconds).rounded())) s" }
        return "\(trimmed(seconds)) s"
    }

    /// bubbleCount 是地图气泡左下角的数量：只有一项时不写（照片上多一个「1」没有意思），不写千分位，
    /// 过大的收成「999+」，免得数字撑到缩略图外面。
    static func bubbleCount(_ count: Int) -> String? {
        guard count > 1 else { return nil }
        return count > 999 ? "999+" : "\(count)"
    }

    /// trimmed 最多保留一位小数并去掉多余的「.0」，负零写成 0。
    static func trimmed(_ value: Double) -> String {
        var text = String(format: "%.1f", value)
        if text.hasSuffix(".0") { text.removeLast(2) }
        return text == "-0" ? "0" : text
    }
}
