import Foundation

/// Place 是照片拍摄过的一个地方；坐标直接交给 Apple 地图，不做火星坐标转换。
struct Place: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let district: String
    let city: String
    let latitude: Double
    let longitude: Double

    /// title 是网格页与详情页上的地点名，形如「凤凰英荟城 (光明区)」：括号是半角、括号前有一个空格。
    var title: String { "\(name) (\(district))" }
}

/// MediaKind 区分照片与视频；视频带时长（秒），网格缩略图的右下角显示它。
enum MediaKind: Hashable, Sendable {
    case photo
    case video(duration: Int)

    var duration: Int? {
        if case .video(let seconds) = self { seconds } else { nil }
    }

    var isVideo: Bool { duration != nil }
}

/// SceneKind 是程序画出来的「照片」的题材：既决定画面，也是搜索里「拍摄内容」能搜到的词。
enum SceneKind: String, CaseIterable, Hashable, Sendable {
    case sunset, skyline, nightLights, mountains, forest, food, flowers, sea, cafe, street

    /// tags 是这类画面在搜索里对应的词，第一个是主要的叫法。
    var tags: [String] {
        switch self {
        case .sunset: ["日落", "天空"]
        case .skyline: ["城市", "建筑"]
        case .nightLights: ["夜景", "灯光"]
        case .mountains: ["山", "风景"]
        case .forest: ["树林", "公园"]
        case .food: ["美食"]
        case .flowers: ["花"]
        case .sea: ["海", "海边"]
        case .cafe: ["咖啡"]
        case .street: ["街景"]
        }
    }
}

/// SceneSpec 是画一张「照片」所需的全部：画什么题材、用哪颗种子，加上长宽比。
struct SceneSpec: Hashable, Sendable {
    let kind: SceneKind
    let seed: UInt64
    /// aspect 是宽 ÷ 高：竖拍 0.75、横拍约 1.33，视频竖屏约 0.5625、横屏约 1.78。
    let aspect: Double
}

/// ExifInfo 是详情页 EXIF 卡片的全部读数。数字都按原始值存，写成文字的规则在 `PlacesFormat`。
struct ExifInfo: Hashable, Sendable {
    /// camera 是机型，如「Apple iPhone 16 Pro Max」。
    let camera: String
    /// format 是文件格式：HEIF、JPEG 或视频的 MOV。
    let format: String
    /// lensName 是镜头的叫法，如「超广角相机」。
    let lensName: String
    /// lensFocalLength 是镜头规格里写的焦距（毫米，等效）。
    let lensFocalLength: Int
    let aperture: Double
    /// style 是摄影风格，如「标准」。
    let style: String
    let width: Int
    let height: Int
    let fileSizeKB: Int
    let iso: Int
    /// focalLength 是底部参数行里的焦距；通常等于 `lensFocalLength`。
    let focalLength: Int
    /// exposureBias 是曝光补偿，单位 ev。
    let exposureBias: Double
    /// shutter 是快门时间，单位秒：0.5 秒以下按 1/N 写，更长的写成「3.5 s」。
    let shutter: Double

    /// isLongExposure 为真时，参数行的快门前显示一枚小月亮：快门慢到 1 秒以上，基本是夜景模式。
    var isLongExposure: Bool { shutter >= 1 }

    /// megapixels 取整数部分，与系统相册一致（6048 × 8064 写成 48 MP）。
    var megapixels: Int { width * height / 1_000_000 }
}

/// MediaItem 是地图上某个地点里的一张照片或一段视频。
struct MediaItem: Identifiable, Hashable, Sendable {
    let id: String
    let placeID: String
    let kind: MediaKind
    let takenAt: Date
    let scene: SceneSpec
    let exif: ExifInfo

    /// tags 是搜索「拍摄内容」时能命中的词：画面题材，再加上「视频」或「照片」。
    var tags: [String] {
        scene.kind.tags + [kind.isVideo ? "视频" : "照片"]
    }
}
