import Foundation
import OneBoxCore

/// PlacesSearchRequest 是一次语义搜索：`text` 是交给模型的话，年、月、类型是缩小范围的筛选，由服务器在算相似度之前就滤掉。
struct PlacesSearchRequest: Equatable, Sendable {
    let text: String
    let year: Int?
    let month: Int?
    let kind: MediaKindFilter?
    let limit: Int

    /// queryItems 是 `GET /api/places/search` 的查询串；服务器要求选月份时同时有年份，所以只有年份在时才带月份。
    var queryItems: [URLQueryItem] {
        var items = [URLQueryItem(name: "q", value: text), URLQueryItem(name: "limit", value: String(limit))]
        if let year {
            items.append(URLQueryItem(name: "year", value: String(year)))
            if let month { items.append(URLQueryItem(name: "month", value: String(month))) }
        }
        if let kind { items.append(URLQueryItem(name: "kind", value: kind.rawValue)) }
        return items
    }
}

/// PlacesAPI 是「地点」页用的接口，只读：服务器上的影像库只能看、不能改。
protocol PlacesAPI: Sendable {
    /// points 取整座库的地点表与每个条目的一行数字（地图聚合、网格、年月筛选与详情的长宽比都靠它）。
    func points() async throws -> PointsWire
    /// search 用一句话找画面（视频还给出命中的时间段）；模型没起来时服务器回 503、库与模型对不上时回 409，原话原样抛出。
    func search(_ request: PlacesSearchRequest) async throws -> SearchWire
    /// info 取一个条目的 EXIF，打开详情的信息卡片时才读。
    func info(id: String) async throws -> InfoWire
    /// video 取一段视频的展示文件（1080p 的 MP4）整个下载下来；播放器从本地文件放，所以拖动进度不再走网络。
    func video(for item: MediaItem) async throws -> Data
}

struct LivePlacesAPI: PlacesAPI {
    let client: APIClient

    /// videoTimeout 是下载一段视频的总时限：展示文件一般几十 MB，慢网络上也要给足时间。
    static let videoTimeout: Duration = .seconds(300)
    /// pointsTimeout 是取地点表的总时限：上万张照片的库有几 MB。
    static let pointsTimeout: Duration = .seconds(60)

    func points() async throws -> PointsWire {
        try await client.get("/places/points", options: RequestOptions(timeout: Self.pointsTimeout))
    }

    func search(_ request: PlacesSearchRequest) async throws -> SearchWire {
        try await client.get("/places/search", query: request.queryItems)
    }

    func info(id: String) async throws -> InfoWire {
        try await client.get("/places/media/\(id)/info")
    }

    func video(for item: MediaItem) async throws -> Data {
        try await client.download(
            item.filePath, query: item.revisionQuery, options: RequestOptions(timeout: Self.videoTimeout))
    }
}
