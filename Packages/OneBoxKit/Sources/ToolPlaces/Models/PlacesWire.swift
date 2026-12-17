import Foundation

// 本文件是 `/api/places/*` 的线上形状，与后端 `backend/internal/modules/places` 的 `api.go`、`names.go`、`search.go` 逐项一致，
// `CodingKeys` 都显式写出。这几个接口只有 iOS 在用（Web 没有对应页面），所以没有 `types.ts`；
// 样例见 `Fixtures/places/`，解码测试在 `PlacesWireTests`。

/// PointsWire 是 `GET /api/places/points`：影像库里每个有坐标、有拍摄时间的条目一行数字，外加按位置归好的地点表。
struct PointsWire: Decodable, Sendable, Equatable {
    /// snapshot 是库快照的版本号。
    let snapshot: Int
    /// tzOffset 是库里年、月所用的时区（秒）：按它分年月，才与服务器上的筛选一致。
    let tzOffset: Int
    /// namesRev 在服务器每起好一个地名时加一。
    let namesRev: Int
    /// pending 是还在排队等起地名的格子数：不为 0 又没有 namesError 时，过一会儿再取一次就会看到新名字。
    let pending: Int
    let namesError: String
    let spots: [SpotWire]
    /// points 的每一行是 `[编号, 纬度, 经度, 拍摄时间, 是否视频, 宽, 高, 时长, 修订号, 地点下标]`，见 `PointRow`。
    let points: [[Double]]

    enum CodingKeys: String, CodingKey {
        case snapshot
        case tzOffset = "tz_offset"
        case namesRev = "names_rev"
        case pending
        case namesError = "names_error"
        case spots
        case points
    }

    init(
        snapshot: Int, tzOffset: Int, namesRev: Int, pending: Int, namesError: String, spots: [SpotWire],
        points: [[Double]]
    ) {
        self.snapshot = snapshot
        self.tzOffset = tzOffset
        self.namesRev = namesRev
        self.pending = pending
        self.namesError = namesError
        self.spots = spots
        self.points = points
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        snapshot = try container.decodeIfPresent(Int.self, forKey: .snapshot) ?? 0
        tzOffset = try container.decodeIfPresent(Int.self, forKey: .tzOffset) ?? 0
        namesRev = try container.decodeIfPresent(Int.self, forKey: .namesRev) ?? 0
        pending = try container.decodeIfPresent(Int.self, forKey: .pending) ?? 0
        namesError = try container.decodeIfPresent(String.self, forKey: .namesError) ?? ""
        spots = try container.decode([SpotWire].self, forKey: .spots)
        points = try container.decode([[Double]].self, forKey: .points)
    }
}

/// PointRow 说明 `PointsWire.points` 每一行里各列的位置。
enum PointRow {
    static let id = 0
    static let latitude = 1
    static let longitude = 2
    static let takenAt = 3
    static let isVideo = 4
    static let width = 5
    static let height = 6
    static let duration = 7
    static let revision = 8
    static let spot = 9
    static let count = 10
}

/// SpotWire 是接口里的一个地点：一个或几个名字相同的街区里照片的汇总。坐标是 WGS-84，取这些照片坐标的平均。
/// name 为空表示还没有名字（排队中，或腾讯没给出）。
struct SpotWire: Decodable, Sendable, Equatable {
    let id: String
    let name: String
    let district: String
    let city: String
    let lat: Double
    let lng: Double
    let count: Int

    enum CodingKeys: String, CodingKey {
        case id, name, district, city, lat, lng, count
    }

    init(id: String, name: String, district: String, city: String, lat: Double, lng: Double, count: Int) {
        self.id = id
        self.name = name
        self.district = district
        self.city = city
        self.lat = lat
        self.lng = lng
        self.count = count
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        district = try container.decodeIfPresent(String.self, forKey: .district) ?? ""
        city = try container.decodeIfPresent(String.self, forKey: .city) ?? ""
        lat = try container.decode(Double.self, forKey: .lat)
        lng = try container.decode(Double.self, forKey: .lng)
        count = try container.decodeIfPresent(Int.self, forKey: .count) ?? 0
    }
}

/// SearchWire 是 `GET /api/places/search`：语义搜索命中的条目，按相似度从高到低。
struct SearchWire: Decodable, Sendable, Equatable {
    let total: Int
    let items: [SearchHitWire]

    enum CodingKeys: String, CodingKey {
        case total, items
    }

    init(total: Int, items: [SearchHitWire]) {
        self.total = total
        self.items = items
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        total = try container.decodeIfPresent(Int.self, forKey: .total) ?? 0
        items = try container.decode([SearchHitWire].self, forKey: .items)
    }
}

/// SearchHitWire 是搜索命中的一个条目：只取编号、相似度与命中的时间段（照片是空数组），别的字段客户端已经从 `points` 里有了。
struct SearchHitWire: Decodable, Sendable, Equatable {
    let id: Int
    let score: Double
    let ranges: [RangeWire]

    enum CodingKeys: String, CodingKey {
        case id, score
        case ranges = "matched_ranges"
    }

    init(id: Int, score: Double, ranges: [RangeWire]) {
        self.id = id
        self.score = score
        self.ranges = ranges
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        score = try container.decodeIfPresent(Double.self, forKey: .score) ?? 0
        ranges = try container.decodeIfPresent([RangeWire].self, forKey: .ranges) ?? []
    }
}

/// RangeWire 是视频里命中的一段：起止都是秒。
struct RangeWire: Decodable, Sendable, Equatable {
    let start: Double
    let end: Double
    let score: Double

    enum CodingKeys: String, CodingKey {
        case start = "start_sec"
        case end = "end_sec"
        case score
    }

    init(start: Double, end: Double, score: Double) {
        self.start = start
        self.end = end
        self.score = score
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        start = try container.decode(Double.self, forKey: .start)
        end = try container.decode(Double.self, forKey: .end)
        score = try container.decodeIfPresent(Double.self, forKey: .score) ?? 0
    }
}

/// InfoWire 是 `GET /api/places/media/<编号>/info`：详情页 EXIF 卡片要的读数。
/// 设备没写的项服务器给 null（或省略），所以数字都是可选的。
struct InfoWire: Decodable, Sendable, Equatable {
    let sourceExt: String
    let sourceSize: Int64
    let exif: ExifWire

    enum CodingKeys: String, CodingKey {
        case sourceExt = "source_ext"
        case sourceSize = "source_size"
        case exif
    }

    init(sourceExt: String, sourceSize: Int64, exif: ExifWire) {
        self.sourceExt = sourceExt
        self.sourceSize = sourceSize
        self.exif = exif
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sourceExt = try container.decodeIfPresent(String.self, forKey: .sourceExt) ?? ""
        sourceSize = try container.decodeIfPresent(Int64.self, forKey: .sourceSize) ?? 0
        exif = try container.decodeIfPresent(ExifWire.self, forKey: .exif) ?? ExifWire()
    }
}

/// ExifWire 是 `InfoWire.exif`：服务器从原件的 EXIF 里挑出的那几项。
struct ExifWire: Decodable, Sendable, Equatable {
    let make: String
    let model: String
    let lens: String
    let fNumber: Double?
    let exposure: Double?
    let iso: Int?
    let focalLength: Double?
    let focalLength35: Double?
    let exposureBias: Double?
    let width: Int
    let height: Int

    enum CodingKeys: String, CodingKey {
        case make, model, lens, iso, width, height, exposure
        case fNumber = "f_number"
        case focalLength = "focal_length"
        case focalLength35 = "focal_length_35"
        case exposureBias = "exposure_bias"
    }

    init(
        make: String = "", model: String = "", lens: String = "", fNumber: Double? = nil, exposure: Double? = nil,
        iso: Int? = nil, focalLength: Double? = nil, focalLength35: Double? = nil, exposureBias: Double? = nil,
        width: Int = 0, height: Int = 0
    ) {
        self.make = make
        self.model = model
        self.lens = lens
        self.fNumber = fNumber
        self.exposure = exposure
        self.iso = iso
        self.focalLength = focalLength
        self.focalLength35 = focalLength35
        self.exposureBias = exposureBias
        self.width = width
        self.height = height
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        make = try container.decodeIfPresent(String.self, forKey: .make) ?? ""
        model = try container.decodeIfPresent(String.self, forKey: .model) ?? ""
        lens = try container.decodeIfPresent(String.self, forKey: .lens) ?? ""
        fNumber = try container.decodeIfPresent(Double.self, forKey: .fNumber)
        exposure = try container.decodeIfPresent(Double.self, forKey: .exposure)
        iso = try container.decodeIfPresent(Int.self, forKey: .iso)
        focalLength = try container.decodeIfPresent(Double.self, forKey: .focalLength)
        focalLength35 = try container.decodeIfPresent(Double.self, forKey: .focalLength35)
        exposureBias = try container.decodeIfPresent(Double.self, forKey: .exposureBias)
        width = try container.decodeIfPresent(Int.self, forKey: .width) ?? 0
        height = try container.decodeIfPresent(Int.self, forKey: .height) ?? 0
    }
}

extension ExifInfo {
    /// init 把接口的读数整理成卡片用的：机型是「厂商 + 型号」，型号里已经带着厂商名（如 `NIKON D750`）就不重复；
    /// 格式取原件的扩展名转大写。
    init(wire: InfoWire) {
        let exif = wire.exif
        let make = exif.make.trimmingCharacters(in: .whitespaces)
        let model = exif.model.trimmingCharacters(in: .whitespaces)
        let brand = make.split(separator: " ").first.map(String.init) ?? ""
        let camera: String
        if model.isEmpty {
            camera = make
        } else if brand.isEmpty || model.lowercased().hasPrefix(brand.lowercased()) {
            camera = model
        } else {
            camera = "\(make) \(model)"
        }
        self.init(
            camera: camera, format: wire.sourceExt.uppercased(), lens: exif.lens.trimmingCharacters(in: .whitespaces),
            aperture: exif.fNumber, shutter: exif.exposure, iso: exif.iso, focalLength: exif.focalLength,
            focalLength35: exif.focalLength35, exposureBias: exif.exposureBias, width: exif.width,
            height: exif.height, fileSize: wire.sourceSize)
    }
}
