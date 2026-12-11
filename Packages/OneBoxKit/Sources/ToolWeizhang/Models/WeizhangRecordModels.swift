import Foundation

// 上游举报记录的模型，对应 Web 的 `modules/weizhang/types.ts`（`RecordCounts`、`RecordItem`、`RecordsPage`）
// 与后端 `records.go` 的 JSON；键名逐个写在 `CodingKeys` 里，不用 `keyDecodingStrategy`。

/// WeizhangRecordCounts 是上游按状态统计的举报数：标签的角标显示它们。
public struct WeizhangRecordCounts: Decodable, Sendable, Equatable {
    public let pending: Int
    public let success: Int
    public let failed: Int

    public init(pending: Int, success: Int, failed: Int) {
        self.pending = pending
        self.success = success
        self.failed = failed
    }

    enum CodingKeys: String, CodingKey {
        case pending
        case success
        case failed
    }
}

/// WeizhangRecordItem 是上游记录里的一条举报；`local` 是本地还留着的那一份（对不上就没有，也就没有「详情」）。
public struct WeizhangRecordItem: Decodable, Sendable, Equatable, Identifiable {
    /// id 是上游的编号，服务器当字符串给（它是长整数，转成浮点会丢精度）。
    public let id: String
    public let reportNum: String
    public let queryCode: String
    public let carNum: String
    public let carTypeLabel: String
    public let reportTypeLabel: String
    /// illegalTime 是北京时间的墙上时间：`2026-11-20 10:00:00`。
    public let illegalTime: String
    /// reportTime 是上游给的受理时间，原样显示。
    public let reportTime: String
    public let location: String
    public let description: String
    public let remark: String
    /// status 是上游的状态码（`0`、`3`、`4`）；服务器今后见到别的码也原样给。
    public let status: String
    public let failureReason: String
    public let local: WeizhangReport?

    public init(
        id: String, reportNum: String = "", queryCode: String = "", carNum: String, carTypeLabel: String = "",
        reportTypeLabel: String, illegalTime: String, reportTime: String = "", location: String = "",
        description: String = "", remark: String = "", status: String, failureReason: String = "",
        local: WeizhangReport? = nil
    ) {
        self.id = id
        self.reportNum = reportNum
        self.queryCode = queryCode
        self.carNum = carNum
        self.carTypeLabel = carTypeLabel
        self.reportTypeLabel = reportTypeLabel
        self.illegalTime = illegalTime
        self.reportTime = reportTime
        self.location = location
        self.description = description
        self.remark = remark
        self.status = status
        self.failureReason = failureReason
        self.local = local
    }

    enum CodingKeys: String, CodingKey {
        case id
        case reportNum = "report_num"
        case queryCode = "query_code"
        case carNum = "car_num"
        case carTypeLabel = "car_type_label"
        case reportTypeLabel = "report_type_label"
        case illegalTime = "illegal_time"
        case reportTime = "report_time"
        case location
        case description
        case remark
        case status
        case failureReason = "failure_reason"
        case local
    }
}

/// WeizhangRecordsPage 是一页举报记录。`hasMore` 只是「这一页满了、后面可能还有」。
public struct WeizhangRecordsPage: Decodable, Sendable, Equatable {
    public let status: String
    public let page: Int
    public let pageSize: Int
    public let hasMore: Bool
    public let counts: WeizhangRecordCounts
    public let items: [WeizhangRecordItem]

    public init(
        status: String, page: Int, pageSize: Int = 10, hasMore: Bool, counts: WeizhangRecordCounts,
        items: [WeizhangRecordItem]
    ) {
        self.status = status
        self.page = page
        self.pageSize = pageSize
        self.hasMore = hasMore
        self.counts = counts
        self.items = items
    }

    enum CodingKeys: String, CodingKey {
        case status
        case page
        case pageSize = "page_size"
        case hasMore = "has_more"
        case counts
        case items
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        status = try values.decode(String.self, forKey: .status)
        page = try values.decode(Int.self, forKey: .page)
        pageSize = try values.decode(Int.self, forKey: .pageSize)
        hasMore = try values.decode(Bool.self, forKey: .hasMore)
        counts = try values.decode(WeizhangRecordCounts.self, forKey: .counts)
        // Go 的空切片会写成 `null`。
        items = try values.decodeIfPresent([WeizhangRecordItem].self, forKey: .items) ?? []
    }
}
