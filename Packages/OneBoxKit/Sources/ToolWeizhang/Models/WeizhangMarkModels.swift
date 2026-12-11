import Foundation

// 打点记录的模型，对应 Web 的 `modules/weizhang/types.ts`（`Mark`、`MarkList`、`ReportRecord`、`ReportResult`）
// 与后端 `marks.go` 的 JSON；键名逐个写在 `CodingKeys` 里，不用 `keyDecodingStrategy`。
// 字段名（驼峰）是固件、云服务、小程序与取时间的脚本共同约定的写法，时间都是 UTC 毫秒。

/// WeizhangMark 是云服务里的一次打点：驾驶员按下遥控器的那一刻。
public struct WeizhangMark: Decodable, Sendable, Equatable, Identifiable {
    /// id 是云服务给的编号，删除与「清空到这一条」都认它；`recordId` 是设备自己的编号，两个不是一回事。
    public let id: Int
    public let deviceId: String
    public let recordId: Int
    public let epochMs: Int
    public let source: String
    public let uploadedAt: Int

    public init(id: Int, deviceId: String, recordId: Int, epochMs: Int, source: String = "RF", uploadedAt: Int = 0) {
        self.id = id
        self.deviceId = deviceId
        self.recordId = recordId
        self.epochMs = epochMs
        self.source = source
        self.uploadedAt = uploadedAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case deviceId
        case recordId
        case epochMs
        case source
        case uploadedAt
    }
}

/// WeizhangMarkList 是全部打点，时刻从新到旧；服务器最多给最新的几千条。
public struct WeizhangMarkList: Decodable, Sendable, Equatable {
    public let records: [WeizhangMark]
    public let count: Int

    public init(records: [WeizhangMark], count: Int? = nil) {
        self.records = records
        self.count = count ?? records.count
    }

    enum CodingKeys: String, CodingKey {
        case records
        case count
    }
}

/// WeizhangClearResult 是「清空」的回答：删掉了几条。
public struct WeizhangClearResult: Decodable, Sendable, Equatable {
    public let deleted: Int

    enum CodingKeys: String, CodingKey {
        case deleted
    }
}

/// WeizhangReportRecord 是从设备上读出来、交给 OneBox 替它报给云服务的一条记录。
public struct WeizhangReportRecord: Encodable, Sendable, Equatable {
    public let recordId: Int
    public let epochMs: Int
    public let source: String

    public init(recordId: Int, epochMs: Int, source: String) {
        self.recordId = recordId
        self.epochMs = epochMs
        self.source = source
    }

    enum CodingKeys: String, CodingKey {
        case recordId
        case epochMs
        case source
    }
}

/// WeizhangReportRequest 是 `POST /marks/report` 的请求体：`device_id` 是设备的编号（MAC），一次 1 到 100 条。
struct WeizhangReportRequest: Encodable, Sendable {
    let deviceID: String
    let records: [WeizhangReportRecord]

    enum CodingKeys: String, CodingKey {
        case deviceID = "device_id"
        case records
    }
}

/// WeizhangReportResult 是上报的结果：`uploadedIDs` 是云服务已经收下的设备记录编号（从旧到新），
/// 只有这些才能从设备上删掉；`failure` 不为空说明后面的没报成。
public struct WeizhangReportResult: Decodable, Sendable, Equatable {
    public let uploaded: Int
    public let created: Int
    public let duplicated: Int
    public let uploadedIDs: [Int]
    public let failure: String

    public init(uploaded: Int, created: Int, duplicated: Int, uploadedIDs: [Int], failure: String = "") {
        self.uploaded = uploaded
        self.created = created
        self.duplicated = duplicated
        self.uploadedIDs = uploadedIDs
        self.failure = failure
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        uploaded = try container.decode(Int.self, forKey: .uploaded)
        created = try container.decode(Int.self, forKey: .created)
        duplicated = try container.decode(Int.self, forKey: .duplicated)
        // Go 的空切片会写成 `null`。
        uploadedIDs = try container.decodeIfPresent([Int].self, forKey: .uploadedIDs) ?? []
        failure = try container.decodeIfPresent(String.self, forKey: .failure) ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case uploaded
        case created
        case duplicated
        case uploadedIDs = "uploaded_ids"
        case failure
    }
}
