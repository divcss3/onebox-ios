import Foundation

/// ExposureParameter 是 EXIF 卡片底部参数行里的一格：一段文字，快门那一格在长曝光时前面多一枚小月亮。
struct ExposureParameter: Hashable, Sendable {
    let text: String
    let systemImage: String?
}

/// PlacesFormat 把时间、时长与 EXIF 读数写成页面上的文字，写法照 iOS 系统相册：
/// 中点分隔、`×` 连接宽高、焦距与曝光补偿带单位、光圈用 `ƒ`；设备没写的读数用「—」占位。
enum PlacesFormat {
    /// missing 是参数行里设备没写的那一项。
    static let missing = "—"

    /// duration 把秒数写成视频缩略图角上的时长：`0:15`、`1:24`，超过一小时是 `1:02:03`。
    static func duration(_ seconds: Int) -> String {
        let seconds = max(0, seconds)
        let hours = seconds / 3600
        let minutes = seconds % 3600 / 60
        let rest = seconds % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, rest) }
        return String(format: "%d:%02d", minutes, rest)
    }

    /// playbackTime 是播放进度上的时间：和 `duration` 同样的写法，但接受带小数的秒数（向下取整，与系统播放器一致）。
    static func playbackTime(_ seconds: Double) -> String {
        duration(seconds.isFinite ? Int(seconds) : 0)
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

    /// lensLine 是 EXIF 卡片第二行：镜头型号（设备写了就原样用）；没写时用焦距与光圈凑一句，两样都没有就是 nil、不画这一行。
    static func lensLine(_ exif: ExifInfo) -> String? {
        if !exif.lens.isEmpty { return exif.lens }
        let parts = [exif.displayFocalLength.map { "\(trimmed($0)) mm" }, exif.aperture.map(aperture)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    /// resolutionLine 是镜头下面那一行：像素、分辨率、文件大小，用中点隔开；读不到的项直接省掉，一项也没有就是 nil。
    static func resolutionLine(_ exif: ExifInfo) -> String? {
        var parts: [String] = []
        if exif.width > 0, exif.height > 0 {
            if exif.megapixels > 0 { parts.append("\(exif.megapixels) MP") }
            parts.append("\(exif.width) × \(exif.height)")
        }
        if exif.fileSize > 0 { parts.append(fileSize(bytes: exif.fileSize)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// fileSize 不到 1 MB 写 KB，不到 1 GB 写一位小数的 MB，再大写一位小数的 GB；按 1024 进位，与系统一致。
    static func fileSize(bytes: Int64) -> String {
        let kb = Double(bytes) / 1024
        if kb < 1024 { return "\(Int(kb.rounded())) KB" }
        let mb = kb / 1024
        if mb < 1024 { return String(format: "%.1f MB", mb) }
        return String(format: "%.1f GB", mb / 1024)
    }

    /// parameters 是 EXIF 卡片底部水平均分的五格：ISO、焦距、曝光补偿、光圈、快门；设备没写的那一格是「—」。
    /// 五样都没有时返回空数组，卡片就不画这一行。
    static func parameters(_ exif: ExifInfo) -> [ExposureParameter] {
        guard
            exif.iso != nil || exif.displayFocalLength != nil || exif.exposureBias != nil || exif.aperture != nil
                || exif.shutter != nil
        else { return [] }
        return [
            ExposureParameter(text: exif.iso.map { "ISO \($0)" } ?? missing, systemImage: nil),
            ExposureParameter(text: exif.displayFocalLength.map { "\(trimmed($0)) mm" } ?? missing, systemImage: nil),
            ExposureParameter(text: exif.exposureBias.map { "\(trimmed($0)) ev" } ?? missing, systemImage: nil),
            ExposureParameter(text: exif.aperture.map(aperture) ?? missing, systemImage: nil),
            ExposureParameter(
                text: exif.shutter.map(shutter) ?? missing, systemImage: exif.isLongExposure ? "moon.fill" : nil),
        ]
    }

    /// aperture 写成「ƒ2.2」。
    static func aperture(_ value: Double) -> String {
        "ƒ\(trimmed(value))"
    }

    /// shutter 不到 1 秒写成分数「1/120 s」，1 秒以上写成「3.5 s」；不是正数的读数当作没有。
    static func shutter(_ seconds: Double) -> String {
        guard seconds > 0 else { return missing }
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
