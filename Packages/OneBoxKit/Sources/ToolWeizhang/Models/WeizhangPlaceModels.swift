import Foundation

/// WeizhangLatLng 是一个经纬度（度）。地图用的火星坐标（GCJ-02）与提交用的 WGS-84 都是它，
/// 由用到它的地方说明是哪一套：页面与地图只认 GCJ-02，提交与照片的 EXIF 只认 WGS-84。
public struct WeizhangLatLng: Codable, Sendable, Equatable {
    public let lat: Double
    public let lng: Double

    public init(lat: Double, lng: Double) {
        self.lat = lat
        self.lng = lng
    }

    enum CodingKeys: String, CodingKey {
        case lat
        case lng
    }
}

/// WeizhangPlace 是一个位置的两套坐标和它的地址（`GET /api/weizhang/geo/locate`）：
/// WGS-84 用于提交与 EXIF，GCJ-02 用于画地图。
public struct WeizhangPlace: Decodable, Sendable, Equatable {
    public let wgs84: WeizhangLatLng
    public let gcj02: WeizhangLatLng
    /// address 查不到时是空串，原因在 `addressError`。
    public let address: String
    public let addressError: String?

    public init(wgs84: WeizhangLatLng, gcj02: WeizhangLatLng, address: String, addressError: String? = nil) {
        self.wgs84 = wgs84
        self.gcj02 = gcj02
        self.address = address
        self.addressError = addressError
    }

    enum CodingKeys: String, CodingKey {
        case wgs84
        case gcj02
        case address
        case addressError = "address_error"
    }
}

/// WeizhangCoordinateSystem 说明传给 `locate` 的坐标属于哪一套：行车记录仪给的是 WGS-84，地图上点出来的是 GCJ-02。
public enum WeizhangCoordinateSystem: String, Sendable, Equatable {
    case wgs84
    case gcj02
}

/// WeizhangReportMeta 是保存举报时随表单送去的 `meta` 字段（JSON）：服务器按它截取视频、写进上游的举报。
public struct WeizhangReportMeta: Encodable, Sendable, Equatable {
    public var uploadID: String
    public var clipStart: Double
    public var clipEnd: Double
    public var carNum: String
    public var carType: String
    public var reportType: Int
    public var illegalAddr: String
    public var locateAddr: String
    public var description: String
    public var illegalTime: String
    /// lat 与 lng 是 WGS-84：提交与照片的 EXIF 都用它。
    public var lat: Double
    public var lng: Double
    public var shotTimes: [Double]

    public init(
        uploadID: String, clipStart: Double, clipEnd: Double, carNum: String, carType: String, reportType: Int,
        illegalAddr: String, locateAddr: String, description: String, illegalTime: String, lat: Double, lng: Double,
        shotTimes: [Double]
    ) {
        self.uploadID = uploadID
        self.clipStart = clipStart
        self.clipEnd = clipEnd
        self.carNum = carNum
        self.carType = carType
        self.reportType = reportType
        self.illegalAddr = illegalAddr
        self.locateAddr = locateAddr
        self.description = description
        self.illegalTime = illegalTime
        self.lat = lat
        self.lng = lng
        self.shotTimes = shotTimes
    }

    enum CodingKeys: String, CodingKey {
        case uploadID = "upload_id"
        case clipStart = "clip_start"
        case clipEnd = "clip_end"
        case carNum = "car_num"
        case carType = "car_type"
        case reportType = "report_type"
        case illegalAddr = "illegal_addr"
        case locateAddr = "locate_addr"
        case description
        case illegalTime = "illegal_time"
        case lat
        case lng
        case shotTimes = "shot_times"
    }
}

/// WeizhangReportUpdate 是 `PUT /api/weizhang/reports/:id` 的 JSON 请求体：只改举报信息，不动视频与截图。
public struct WeizhangReportUpdate: Encodable, Sendable, Equatable {
    public var carNum: String
    public var carType: String
    public var reportType: Int
    public var illegalAddr: String
    public var locateAddr: String
    public var description: String
    public var illegalTime: String
    public var lat: Double
    public var lng: Double

    public init(
        carNum: String, carType: String, reportType: Int, illegalAddr: String, locateAddr: String,
        description: String, illegalTime: String, lat: Double, lng: Double
    ) {
        self.carNum = carNum
        self.carType = carType
        self.reportType = reportType
        self.illegalAddr = illegalAddr
        self.locateAddr = locateAddr
        self.description = description
        self.illegalTime = illegalTime
        self.lat = lat
        self.lng = lng
    }

    enum CodingKeys: String, CodingKey {
        case carNum = "car_num"
        case carType = "car_type"
        case reportType = "report_type"
        case illegalAddr = "illegal_addr"
        case locateAddr = "locate_addr"
        case description
        case illegalTime = "illegal_time"
        case lat
        case lng
    }
}
