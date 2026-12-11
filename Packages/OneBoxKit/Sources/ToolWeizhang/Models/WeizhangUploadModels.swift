import Foundation

// 这些模型对应 Web 的 `modules/weizhang/types.ts` 里上传与识别的部分和后端 `uploads.go`、`ocr.go` 的 JSON：
// 键名逐个写在 `CodingKeys` 里，Go 会把空切片写成 `null`，所以数组一律「缺了或为 null 就是空」。

/// WeizhangUploadInput 是开始（或接上）一次上传的请求。服务器按名字、大小、修改时间认出「同一个文件」，
/// 同一个文件再来一次，已经收到的分片不会重传。
public struct WeizhangUploadInput: Encodable, Sendable, Equatable {
    public let name: String
    public let size: Int64
    /// lastModified 是文件的修改时间，毫秒时间戳，与 Web 的 `File.lastModified` 同一个口径。
    public let lastModified: Int64

    public init(name: String, size: Int64, lastModified: Int64) {
        self.name = name
        self.size = size
        self.lastModified = lastModified
    }

    enum CodingKeys: String, CodingKey {
        case name
        case size
        case lastModified = "last_modified"
    }
}

/// WeizhangUploadSession 是服务器上的一次上传：分片怎么切、已经收到了哪几片。
public struct WeizhangUploadSession: Decodable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let size: Int64
    /// chunkSize 是每一片的字节数（最后一片可以短），由服务器定，客户端照切。
    public let chunkSize: Int
    public let totalChunks: Int
    /// received 是服务器已经收到的分片序号；顺序不保证。
    public let received: [Int]
    public let complete: Bool

    public init(
        id: String, name: String, size: Int64, chunkSize: Int, totalChunks: Int, received: [Int], complete: Bool
    ) {
        self.id = id
        self.name = name
        self.size = size
        self.chunkSize = chunkSize
        self.totalChunks = totalChunks
        self.received = received
        self.complete = complete
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case size
        case chunkSize = "chunk_size"
        case totalChunks = "total_chunks"
        case received
        case complete
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        size = try container.decode(Int64.self, forKey: .size)
        chunkSize = try container.decode(Int.self, forKey: .chunkSize)
        totalChunks = try container.decode(Int.self, forKey: .totalChunks)
        received = try container.decodeIfPresent([Int].self, forKey: .received) ?? []
        complete = try container.decode(Bool.self, forKey: .complete)
    }

    /// chunkLength 是第 `index` 片应有的字节数：除最后一片外都是满的。
    func chunkLength(at index: Int) -> Int64 {
        index < totalChunks - 1 ? Int64(chunkSize) : size - Int64(totalChunks - 1) * Int64(chunkSize)
    }
}

/// WeizhangUploadProgress 是上传的进度：服务器已经收到的字节数与文件总大小。
public struct WeizhangUploadProgress: Sendable, Equatable {
    public let sent: Int64
    public let total: Int64

    public init(sent: Int64, total: Int64) {
        self.sent = sent
        self.total = total
    }
}

/// WeizhangFrameResult 是首帧的识别结果（`POST /api/weizhang/recognize/frame`）：识别不出的项是零值，由用户手填。
public struct WeizhangFrameResult: Decodable, Sendable, Equatable {
    /// time 是读出的违法时间，`2026-12-06 08:11:30` 这样的写法；没读出来是空串。
    public let time: String
    public let hasGPS: Bool
    /// lat 与 lng 是行车记录仪给的 WGS-84 坐标，`hasGPS` 为假时没有意义。
    public let lat: Double
    public let lng: Double
    /// timeText 与 gpsText 是 OCR 读到的原文，识别错了时用来核对是哪里出的问题。
    public let timeText: String
    public let gpsText: String

    public init(time: String, hasGPS: Bool, lat: Double, lng: Double, timeText: String, gpsText: String) {
        self.time = time
        self.hasGPS = hasGPS
        self.lat = lat
        self.lng = lng
        self.timeText = timeText
        self.gpsText = gpsText
    }

    enum CodingKeys: String, CodingKey {
        case time
        case hasGPS = "has_gps"
        case lat
        case lng
        case timeText = "time_text"
        case gpsText = "gps_text"
    }
}

/// WeizhangPlateResult 是车牌图的识别结果（`POST /api/weizhang/recognize/plate`）。
public struct WeizhangPlateResult: Decodable, Sendable, Equatable {
    /// plate 为空表示没识别出车牌。
    public let plate: String
    /// carType 是按位数推断的车牌类型代码，推断不出为空串；名称要拿 `WeizhangMeta.carTypes` 去对。
    public let carType: String
    public let text: String

    public init(plate: String, carType: String, text: String) {
        self.plate = plate
        self.carType = carType
        self.text = text
    }

    enum CodingKeys: String, CodingKey {
        case plate
        case carType = "car_type"
        case text
    }
}
