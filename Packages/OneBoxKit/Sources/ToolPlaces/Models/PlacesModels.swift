import Foundation

/// Place 是照片拍摄过的一个地方：服务器把拍在同一片街区、起出来的名字也相同的照片归成一处（`names.go` 的「地点」）。
/// 服务器给的坐标是 WGS-84（照片的 GPS）；Apple 地图在中国大陆用火星坐标，MapKit 不会替标注换算，
/// 摆到地图上的位置一律用换算过的 `mapLatitude` 与 `mapLongitude`（见 `MapDatum`）。
struct Place: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let district: String
    let city: String
    /// latitude 与 longitude 是服务器给的 WGS-84 坐标，保持原样。
    let latitude: Double
    let longitude: Double
    /// mapLatitude 与 mapLongitude 是这个地点在 Apple 地图上该摆的位置：聚合、气泡与镜头都用它。
    let mapLatitude: Double
    let mapLongitude: Double
    /// haystack 是名字、区、城市转成小写的三段：搜索时逐段找词，建地点时算一次，几万个条目逐个比对时不必反复转小写。
    private let haystack: [String]

    init(id: String, name: String, district: String, city: String, latitude: Double, longitude: Double) {
        self.id = id
        self.name = name
        self.district = district
        self.city = city
        self.latitude = latitude
        self.longitude = longitude
        let onMap = MapDatum.mapCoordinate(latitude: latitude, longitude: longitude)
        mapLatitude = onMap.latitude
        mapLongitude = onMap.longitude
        haystack = [name, district, city].map { $0.lowercased() }
    }

    /// matches 说明名字、区、城市里有没有哪一段含着这个词；`term` 要先转成小写。
    func matches(_ term: String) -> Bool {
        haystack.contains { $0.contains(term) }
    }

    /// title 是网格页与详情页上的地点名，形如「凤凰英荟城 (光明区)」：括号是半角、括号前有一个空格。
    /// 名字还没起好（排队中，或在海上、荒野里查不到地名）时退回城市，再没有就是「未命名地点」。
    var title: String {
        guard !name.isEmpty else { return city.isEmpty ? PlacesCopy.unnamedPlace : city }
        return district.isEmpty || district == name ? name : "\(name) (\(district))"
    }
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

/// MatchRange 是一段视频里与搜索词相配的时间段（秒）：视频的进度条上把它标成蓝色。
struct MatchRange: Hashable, Sendable {
    let start: Double
    let end: Double
    let score: Double
}

/// MediaItem 是地图上某个地点里的一张照片或一段视频。它只带地图与网格要用的几项（来自 `points` 的一行数字），
/// EXIF 在打开详情时才向服务器要（见 `ExifInfo`）。
struct MediaItem: Identifiable, Hashable, Sendable {
    let id: String
    let placeID: String
    let kind: MediaKind
    let takenAt: Date
    /// year 与 month 按库里记的时区取（`PointsWire.tzOffset`）：列表的年份筛选与搜索词里的年月，与服务器的口径一致。
    let year: Int
    let month: Int
    /// aspect 是宽 ÷ 高：图还没到时详情页就能先摆好它的位置，飞行动画的起点也靠它。
    let aspect: Double
    /// revision 是条目的修订号，跟在图片地址的 `v` 后面：库里换了文件它就变，缓存不会拿到旧图。
    let revision: Int

    /// thumbPath 与 filePath 是 `/api` 之后的路径：缩略图（200×200 的 WebP），与展示文件（照片是 2560 px 的 WebP、视频是 1080p 的 MP4）。
    var thumbPath: String { "/places/media/\(id)/thumb" }
    var filePath: String { "/places/media/\(id)/file" }

    var revisionQuery: [URLQueryItem] { [URLQueryItem(name: "v", value: String(revision))] }

    /// thumbKey 标识「这一张的这一版缩略图」：编号加修订号，与取图时缓存用的地址（路径加 `v`）一一对应。
    var thumbKey: String { "\(id)@\(revision)" }
}

/// ExifInfo 是详情页 EXIF 卡片的读数，来自 `GET /api/places/media/<id>/info`。
/// 设备没写的项是 nil：卡片上对应的一格写「—」，整行都没有就不画那一行。数字都按原始值存，写成文字的规则在 `PlacesFormat`。
struct ExifInfo: Hashable, Sendable {
    /// camera 是机型，如「Apple iPhone 16 Pro Max」；读不出来是空串。
    let camera: String
    /// format 是原件的文件格式，如「HEIC」「JPEG」「MOV」。
    let format: String
    /// lens 是镜头型号，设备没写就是空串。
    let lens: String
    let aperture: Double?
    /// shutter 是快门时间，单位秒。
    let shutter: Double?
    let iso: Int?
    /// focalLength 是镜头的真实焦距，focalLength35 是换算成 35 毫米相机的等效焦距（卡片上优先显示它）。
    let focalLength: Double?
    let focalLength35: Double?
    /// exposureBias 是曝光补偿，单位 ev。
    let exposureBias: Double?
    /// width 与 height 是原件的像素；视频与读不出来时为 0。
    let width: Int
    let height: Int
    /// fileSize 是原件的字节数。
    let fileSize: Int64

    /// isLongExposure 为真时，参数行的快门前显示一枚小月亮：快门慢到 1 秒以上，基本是夜景模式。
    var isLongExposure: Bool { (shutter ?? 0) >= 1 }

    /// megapixels 取整数部分，与系统相册一致（6048 × 8064 写成 48 MP）；没有像素就是 0。
    var megapixels: Int { width * height / 1_000_000 }

    /// displayFocalLength 是参数行里的焦距：有等效焦距就用它，没有再用真实焦距。
    var displayFocalLength: Double? { focalLength35 ?? focalLength }
}
