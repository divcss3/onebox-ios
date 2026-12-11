import Foundation

// 这些模型对应 Web 的 `modules/weizhang/types.ts` 与后端 `backend/internal/modules/weizhang` 的 JSON：键名逐个写在 `CodingKeys` 里，
// Go 会把空切片写成 `null`，所以数组一律「缺了或为 null 就是空」。

/// WeizhangReportType 是下拉框里的一种违法类型：`value` 是上游的类型编号。
public struct WeizhangReportType: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let value: Int
    public let label: String

    public var id: Int { value }

    public init(value: Int, label: String) {
        self.value = value
        self.label = label
    }

    enum CodingKeys: String, CodingKey {
        case value
        case label
    }
}

/// WeizhangCarType 是车牌类型，`code` 是上游的类型代码。
public struct WeizhangCarType: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let code: String
    public let label: String

    public var id: String { code }

    public init(code: String, label: String) {
        self.code = code
        self.label = label
    }

    enum CodingKeys: String, CodingKey {
        case code
        case label
    }
}

/// WeizhangMeta 是页面启动时需要的静态信息与当前配置状态（`GET /api/weizhang/meta`）。
public struct WeizhangMeta: Decodable, Sendable, Equatable {
    public let reportTypes: [WeizhangReportType]
    public let carTypes: [WeizhangCarType]
    public let defaultReportType: Int
    public let shotCount: Int
    /// chunkSize 是原始视频分片上传的分片大小（字节），由服务器定。
    public let chunkSize: Int
    public let maxVideoBytes: Int64
    /// maxClipBytes 是截出来的视频的大小上限：超过上游就不收。
    public let maxClipBytes: Int64
    /// mapReady 为真：系统设置里已经保存了腾讯地图的 Key，地图和地址解析才能用。
    public let mapReady: Bool
    /// profileMissing 是举报人资料里提交举报还缺的字段名，空表示已填全。
    public let profileMissing: [String]
    /// recordsReady 为真：查看举报记录要的 token 与两项查询凭据都填了；没填时不去问上游，直接提示去补。
    public let recordsReady: Bool

    public init(
        reportTypes: [WeizhangReportType], carTypes: [WeizhangCarType], defaultReportType: Int, shotCount: Int,
        chunkSize: Int, maxVideoBytes: Int64, maxClipBytes: Int64, mapReady: Bool, profileMissing: [String],
        recordsReady: Bool
    ) {
        self.reportTypes = reportTypes
        self.carTypes = carTypes
        self.defaultReportType = defaultReportType
        self.shotCount = shotCount
        self.chunkSize = chunkSize
        self.maxVideoBytes = maxVideoBytes
        self.maxClipBytes = maxClipBytes
        self.mapReady = mapReady
        self.profileMissing = profileMissing
        self.recordsReady = recordsReady
    }

    enum CodingKeys: String, CodingKey {
        case reportTypes = "report_types"
        case carTypes = "car_types"
        case defaultReportType = "default_report_type"
        case shotCount = "shot_count"
        case chunkSize = "chunk_size"
        case maxVideoBytes = "max_video_bytes"
        case maxClipBytes = "max_clip_bytes"
        case mapReady = "map_ready"
        case profileMissing = "profile_missing"
        case recordsReady = "records_ready"
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        reportTypes = try values.decodeIfPresent([WeizhangReportType].self, forKey: .reportTypes) ?? []
        carTypes = try values.decodeIfPresent([WeizhangCarType].self, forKey: .carTypes) ?? []
        defaultReportType = try values.decode(Int.self, forKey: .defaultReportType)
        shotCount = try values.decode(Int.self, forKey: .shotCount)
        chunkSize = try values.decode(Int.self, forKey: .chunkSize)
        maxVideoBytes = try values.decode(Int64.self, forKey: .maxVideoBytes)
        maxClipBytes = try values.decode(Int64.self, forKey: .maxClipBytes)
        mapReady = try values.decode(Bool.self, forKey: .mapReady)
        profileMissing = try values.decodeIfPresent([String].self, forKey: .profileMissing) ?? []
        recordsReady = try values.decode(Bool.self, forKey: .recordsReady)
    }
}

/// WeizhangProfileField 是举报人资料的一项和它已保存的值，没填为空串。`optional` 的字段只为查看举报记录而填，不填也能提交举报。
public struct WeizhangProfileField: Codable, Sendable, Equatable, Identifiable {
    public let key: String
    public let label: String
    public let value: String
    public let optional: Bool

    public var id: String { key }

    public init(key: String, label: String, value: String, optional: Bool) {
        self.key = key
        self.label = label
        self.value = value
        self.optional = optional
    }

    enum CodingKeys: String, CodingKey {
        case key
        case label
        case value
        case optional
    }
}

/// WeizhangProfileView 是举报人资料（`GET` 与 `PUT /api/weizhang/profile` 的回答）。
public struct WeizhangProfileView: Decodable, Sendable, Equatable {
    public let fields: [WeizhangProfileField]

    public init(fields: [WeizhangProfileField]) {
        self.fields = fields
    }

    enum CodingKeys: String, CodingKey {
        case fields
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        fields = try values.decodeIfPresent([WeizhangProfileField].self, forKey: .fields) ?? []
    }
}

/// WeizhangProfileChange 是保存资料时只带上改过的字段：`set` 是新值，`clear` 是要清除的项；两样都没有就不用保存。
public struct WeizhangProfileChange: Encodable, Sendable, Equatable {
    public var set: [String: String]
    public var clear: [String]

    public init(set: [String: String] = [:], clear: [String] = []) {
        self.set = set
        self.clear = clear
    }

    /// 写成 `self.set`：属性体的开头是 `set` 会被当成存取器关键字。
    public var isEmpty: Bool { self.set.isEmpty && clear.isEmpty }

    enum CodingKeys: String, CodingKey {
        case set
        case clear
    }

    /// 空的那一项不写进请求体：服务器据此只处理有的那一样（与 Web 的 `ProfileChange` 一致）。
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if !set.isEmpty { try container.encode(set, forKey: .set) }
        if !clear.isEmpty { try container.encode(clear, forKey: .clear) }
    }
}

/// WeizhangPreset 是一条常用的违法地址。
public struct WeizhangPreset: Codable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let address: String

    public init(id: Int, address: String) {
        self.id = id
        self.address = address
    }

    enum CodingKeys: String, CodingKey {
        case id
        case address
    }
}

/// WeizhangPresetRequest 是新增与修改常用地址的请求体。
struct WeizhangPresetRequest: Encodable, Sendable {
    let address: String

    enum CodingKeys: String, CodingKey {
        case address
    }
}

/// WeizhangReportStatus 是一条本地举报的状态：待提交（`scheduled`）、提交中、提交失败，提交成功后是 `submitted`（只在服务器上再留十天）。
/// 取值来自服务器，不认识的也原样留着（界面上照原样显示），所以是带原始值的结构而不是枚举。
public struct WeizhangReportStatus: RawRepresentable, Hashable, Sendable, Codable {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }

    public static let scheduled = WeizhangReportStatus(rawValue: "scheduled")
    public static let submitting = WeizhangReportStatus(rawValue: "submitting")
    public static let failed = WeizhangReportStatus(rawValue: "failed")
    public static let submitted = WeizhangReportStatus(rawValue: "submitted")

    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// WeizhangReportShot 是一张保存下来的截图：取自视频的哪一秒、尺寸与大小。
public struct WeizhangReportShot: Codable, Sendable, Equatable, Identifiable {
    public let seq: Int
    public let videoTime: Double
    public let width: Int
    public let height: Int
    public let size: Int64

    public var id: Int { seq }

    public init(seq: Int, videoTime: Double, width: Int, height: Int, size: Int64) {
        self.seq = seq
        self.videoTime = videoTime
        self.width = width
        self.height = height
        self.size = size
    }

    enum CodingKeys: String, CodingKey {
        case seq
        case videoTime = "video_time"
        case width
        case height
        case size
    }
}

/// WeizhangReport 是本地保存的一条举报。时间都是 UTC 的 RFC 3339，违法时间除外（北京时间的墙上时间 `2026-11-20 10:00:00`）。
public struct WeizhangReport: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let status: WeizhangReportStatus
    public let carNum: String
    public let carType: String
    public let carTypeLabel: String
    public let reportType: Int
    public let reportTypeLabel: String
    public let illegalAddr: String
    public let locateAddr: String
    public let description: String
    public let illegalTime: String
    public let lat: Double
    public let lng: Double
    public let clipStart: Double
    public let clipEnd: Double
    public let videoName: String
    public let videoSize: Int64
    public let submitAt: String
    /// nextTryAt 是失败后排队等重试的时刻；没有就是没在等重试。
    public let nextTryAt: String?
    public let attempts: Int
    public let lastError: String
    /// submittedAt 与 expiresAt 只有已提交的举报才有：上游收下它的时刻，与本地的视频、截图被清掉的时刻。
    public let submittedAt: String?
    public let expiresAt: String?
    public let createdAt: String
    public let shots: [WeizhangReportShot]

    public init(
        id: Int, status: WeizhangReportStatus, carNum: String, carType: String, carTypeLabel: String, reportType: Int,
        reportTypeLabel: String, illegalAddr: String, locateAddr: String, description: String, illegalTime: String,
        lat: Double, lng: Double, clipStart: Double, clipEnd: Double, videoName: String, videoSize: Int64,
        submitAt: String, nextTryAt: String? = nil, attempts: Int, lastError: String, submittedAt: String? = nil,
        expiresAt: String? = nil, createdAt: String, shots: [WeizhangReportShot]
    ) {
        self.id = id
        self.status = status
        self.carNum = carNum
        self.carType = carType
        self.carTypeLabel = carTypeLabel
        self.reportType = reportType
        self.reportTypeLabel = reportTypeLabel
        self.illegalAddr = illegalAddr
        self.locateAddr = locateAddr
        self.description = description
        self.illegalTime = illegalTime
        self.lat = lat
        self.lng = lng
        self.clipStart = clipStart
        self.clipEnd = clipEnd
        self.videoName = videoName
        self.videoSize = videoSize
        self.submitAt = submitAt
        self.nextTryAt = nextTryAt
        self.attempts = attempts
        self.lastError = lastError
        self.submittedAt = submittedAt
        self.expiresAt = expiresAt
        self.createdAt = createdAt
        self.shots = shots
    }

    enum CodingKeys: String, CodingKey {
        case id
        case status
        case carNum = "car_num"
        case carType = "car_type"
        case carTypeLabel = "car_type_label"
        case reportType = "report_type"
        case reportTypeLabel = "report_type_label"
        case illegalAddr = "illegal_addr"
        case locateAddr = "locate_addr"
        case description
        case illegalTime = "illegal_time"
        case lat
        case lng
        case clipStart = "clip_start"
        case clipEnd = "clip_end"
        case videoName = "video_name"
        case videoSize = "video_size"
        case submitAt = "submit_at"
        case nextTryAt = "next_try_at"
        case attempts
        case lastError = "last_error"
        case submittedAt = "submitted_at"
        case expiresAt = "expires_at"
        case createdAt = "created_at"
        case shots
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int.self, forKey: .id)
        status = try values.decode(WeizhangReportStatus.self, forKey: .status)
        carNum = try values.decode(String.self, forKey: .carNum)
        carType = try values.decode(String.self, forKey: .carType)
        carTypeLabel = try values.decode(String.self, forKey: .carTypeLabel)
        reportType = try values.decode(Int.self, forKey: .reportType)
        reportTypeLabel = try values.decode(String.self, forKey: .reportTypeLabel)
        illegalAddr = try values.decode(String.self, forKey: .illegalAddr)
        locateAddr = try values.decode(String.self, forKey: .locateAddr)
        description = try values.decode(String.self, forKey: .description)
        illegalTime = try values.decode(String.self, forKey: .illegalTime)
        lat = try values.decode(Double.self, forKey: .lat)
        lng = try values.decode(Double.self, forKey: .lng)
        clipStart = try values.decode(Double.self, forKey: .clipStart)
        clipEnd = try values.decode(Double.self, forKey: .clipEnd)
        videoName = try values.decode(String.self, forKey: .videoName)
        videoSize = try values.decode(Int64.self, forKey: .videoSize)
        submitAt = try values.decode(String.self, forKey: .submitAt)
        nextTryAt = try values.decodeIfPresent(String.self, forKey: .nextTryAt)
        attempts = try values.decode(Int.self, forKey: .attempts)
        lastError = try values.decode(String.self, forKey: .lastError)
        submittedAt = try values.decodeIfPresent(String.self, forKey: .submittedAt)
        expiresAt = try values.decodeIfPresent(String.self, forKey: .expiresAt)
        createdAt = try values.decode(String.self, forKey: .createdAt)
        shots = try values.decodeIfPresent([WeizhangReportShot].self, forKey: .shots) ?? []
    }
}
