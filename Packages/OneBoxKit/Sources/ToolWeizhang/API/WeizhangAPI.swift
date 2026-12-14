import Foundation
import OneBoxCore

// 违章举报页的接口按用处拆成几个小协议：一个视图模型只依赖它用到的那一个，测试里的假接口也只要实现那几个方法。
// 读取都由页面就地说明失败、不弹提示；新增、修改、删除失败时服务器的原话（「已经有同样的预设地址了」）就是最好的提示，
// 交给调用方用 `describeError` 说出来。任何测试都不会向真实的上游或云服务发请求，更不会提交真实的举报。

/// WeizhangMetaAPI 是页面启动时要的静态信息。
public protocol WeizhangMetaAPI: Sendable {
    func meta() async throws -> WeizhangMeta
}

/// WeizhangProfileAPI 是举报人资料的读与存。
public protocol WeizhangProfileAPI: Sendable {
    func profile() async throws -> WeizhangProfileView
    /// saveProfile 只带上改过的字段，回的是保存后的完整资料。
    func saveProfile(_ change: WeizhangProfileChange) async throws -> WeizhangProfileView
}

/// WeizhangPresetsAPI 是常用违法地址的增删改查。
public protocol WeizhangPresetsAPI: Sendable {
    func presets() async throws -> [WeizhangPreset]
    func addPreset(address: String) async throws -> WeizhangPreset
    func updatePreset(id: Int, address: String) async throws -> WeizhangPreset
    func removePreset(id: Int) async throws
}

/// WeizhangReportsAPI 是本地保存的举报：待提交的列表，以及对其中一条的「立即提交」与删除。
public protocol WeizhangReportsAPI: Sendable {
    func reports() async throws -> [WeizhangReport]
    /// updateReport 只改举报信息（车牌、地址、时间与坐标等），不改视频与截图；状态须是待提交或失败。
    func updateReport(id: Int, _ body: WeizhangReportUpdate) async throws -> WeizhangReport
    /// submitReport 让一条举报马上提交，不等约定的时刻；回的是服务器接手之后的这一条（多半是「提交中」）。
    /// 这一步只是请服务器提交，结果要等列表里的状态变化；服务器会在资料不全、已过时限时直接拒绝，原话就是提示。
    func submitReport(id: Int) async throws -> WeizhangReport
    /// removeReport 删掉一条举报；正在提交的删不掉。
    func removeReport(id: Int) async throws
}

/// WeizhangReportMediaAPI 取一条举报保存下来的、已截取的视频。截图是图片，走 `RemoteImageCache`，不在这里。
public protocol WeizhangReportMediaAPI: Sendable {
    /// reportVideo 下载这条举报要提交的那一段视频：看到什么，上游就收到什么。
    func reportVideo(id: Int) async throws -> Data
}

/// WeizhangRecordsAPI 是上游的举报记录（受理中、审核通过、审核未通过）。
public protocol WeizhangRecordsAPI: Sendable {
    /// records 取某一类的一页：`status` 是上游的状态码（`0`、`3`、`4`），页码从 1 起，每页几条由服务器定。
    func records(status: String, page: Int) async throws -> WeizhangRecordsPage
}

/// WeizhangMarksAPI 是打点记录：云服务里存着的遥控器按键时刻，以及替手机上报设备里读出来的记录。
/// 这些接口都由 OneBox 带着上报口令去问云服务，口令从不到手机。
public protocol WeizhangMarksAPI: Sendable {
    func marks() async throws -> WeizhangMarkList
    /// removeMark 删一条；云服务说没有这一条时回 404（别处已经删掉了）。
    func removeMark(id: Int) async throws
    /// clearMarks 删掉编号不超过 `upTo` 的全部：清空时遥控器照样会按，用户没见过的新记录不能被一起清掉。回的是删掉几条。
    func clearMarks(upTo: Int) async throws -> Int
    /// reportMarks 把设备里读出的记录交给 OneBox，由它从旧到新逐条报给云服务，遇到第一个失败就停。
    func reportMarks(deviceID: String, records: [WeizhangReportRecord]) async throws -> WeizhangReportResult
}

/// WeizhangUploadAPI 是原视频的分片续传：服务器按文件的名字、大小、修改时间认出「同一个文件」，`upload` 回的是它已经收到的分片。
public protocol WeizhangUploadAPI: Sendable {
    /// createUpload 开始一次上传；同一个文件已经有会话时接上它（回的 `received` 里是已经收到的分片）。
    func createUpload(_ input: WeizhangUploadInput) async throws -> WeizhangUploadSession
    func upload(id: String) async throws -> WeizhangUploadSession
    /// putChunk 传一片：请求体就是这一片的原始字节，回的是服务器此刻的账。
    func putChunk(id: String, index: Int, bytes: Data) async throws -> WeizhangUploadSession
    /// deleteUpload 删掉服务器上这次上传已经收到的分片。
    func deleteUpload(id: String) async throws
}

/// WeizhangRecognizeAPI 是识别：首帧里的时间与位置，和一张车牌图里的车牌。请求体都是图片本身。
public protocol WeizhangRecognizeAPI: Sendable {
    func recognizeFrame(jpeg: Data) async throws -> WeizhangFrameResult
    func recognizePlate(image: Data, contentType: String) async throws -> WeizhangPlateResult
}

/// WeizhangGeoAPI 换算坐标并查地址。静态地图的图片不走它：图片要带凭据取，由 `RemoteImageCache` 按 `WeizhangGeo` 的参数去取。
public protocol WeizhangGeoAPI: Sendable {
    /// locate 把一个位置换成两套坐标并查出地址；`system` 说明传入的坐标属于哪一套。
    func locate(_ point: WeizhangLatLng, from system: WeizhangCoordinateSystem) async throws -> WeizhangPlace
}

/// WeizhangReportWriteAPI 是保存举报：只是存在服务器上等到点自动提交，这一步并不向上游提交。
public protocol WeizhangReportWriteAPI: Sendable {
    /// createReport 送去举报的详情与截图（JPEG，按截取的顺序）；服务器用上传好的原视频按起止点截取，回的是存下来的这一条。
    func createReport(_ meta: WeizhangReportMeta, shots: [Data]) async throws -> WeizhangReport
}

/// LiveWeizhangAPI 走 `APIClient` 调后端。
public enum WeizhangReportPath {
    /// update 是 `PUT /api/weizhang/reports/:id` 在 client 上的前缀（`scripts/ios-contract.test.mjs` 对着 Web 与后端核对）。
    public static let update = "/weizhang/reports/"
}

public struct LiveWeizhangAPI:
    WeizhangMetaAPI, WeizhangProfileAPI, WeizhangPresetsAPI, WeizhangReportsAPI, WeizhangReportMediaAPI,
    WeizhangRecordsAPI, WeizhangMarksAPI, WeizhangUploadAPI, WeizhangRecognizeAPI, WeizhangGeoAPI,
    WeizhangReportWriteAPI
{
    /// reportTimeout 与 Web 的 `REPORT_TIMEOUT_MS` 一致：OneBox 要逐条（最多 100 条）报给云服务，一次请求可能要几十秒。
    static let reportTimeout: Duration = .seconds(60)
    /// recordsTimeout 与 Web 的 `RECORDS_TIMEOUT_MS` 一致：服务器查一页最多等上游 20 秒，这里多留 10 秒，
    /// 客户端先放弃的话，看到的是「超时」而不是上游的真实回答。
    static let recordsTimeout: Duration = .seconds(30)
    /// chunkTimeout 与 Web 的 `CHUNK_TIMEOUT_MS` 一致：一片 8 MiB，手机走蜂窝网络的上行可能只有几百 KB/s。
    static let chunkTimeout: Duration = .seconds(300)
    /// recognizeTimeout 与 Web 的 `OCR_TIMEOUT_MS` 一致：服务器要依次让 OCR 读两张小图，慢机器上要几十秒。
    static let recognizeTimeout: Duration = .seconds(90)
    /// videoTimeout 是下载一段已截取的视频的时限：几十 MB，手机走蜂窝网络时要几十秒；给足 5 分钟，慢和断开才分得清。
    /// Web 的 `<video>` 自己边下边播、没有这个时限，这里是整段下完才播。
    static let videoTimeout: Duration = .seconds(300)

    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func meta() async throws -> WeizhangMeta {
        try await client.get("/weizhang/meta")
    }

    public func profile() async throws -> WeizhangProfileView {
        try await client.get("/weizhang/profile")
    }

    public func saveProfile(_ change: WeizhangProfileChange) async throws -> WeizhangProfileView {
        try await client.put("/weizhang/profile", body: try .json(change))
    }

    public func presets() async throws -> [WeizhangPreset] {
        // Go 的空切片会写成 `null`。
        let list: [WeizhangPreset]? = try await client.get("/weizhang/presets")
        return list ?? []
    }

    public func addPreset(address: String) async throws -> WeizhangPreset {
        try await client.post("/weizhang/presets", body: try .json(WeizhangPresetRequest(address: address)))
    }

    public func updatePreset(id: Int, address: String) async throws -> WeizhangPreset {
        try await client.put("/weizhang/presets/\(id)", body: try .json(WeizhangPresetRequest(address: address)))
    }

    public func removePreset(id: Int) async throws {
        try await client.delete("/weizhang/presets/\(id)")
    }

    public func reports() async throws -> [WeizhangReport] {
        let list: [WeizhangReport]? = try await client.get("/weizhang/reports")
        return list ?? []
    }

    public func updateReport(id: Int, _ body: WeizhangReportUpdate) async throws -> WeizhangReport {
        try await client.put("\(WeizhangReportPath.update)\(id)", body: try .json(body))
    }

    public func submitReport(id: Int) async throws -> WeizhangReport {
        try await client.post("/weizhang/reports/\(id)/submit")
    }

    public func removeReport(id: Int) async throws {
        try await client.delete("/weizhang/reports/\(id)")
    }

    public func reportVideo(id: Int) async throws -> Data {
        try await client.download(
            WeizhangMedia.videoPath(report: id), options: RequestOptions(timeout: Self.videoTimeout))
    }

    public func records(status: String, page: Int) async throws -> WeizhangRecordsPage {
        try await client.get(
            "/weizhang/records",
            query: [URLQueryItem(name: "status", value: status), URLQueryItem(name: "page", value: String(page))],
            options: RequestOptions(timeout: Self.recordsTimeout))
    }

    public func marks() async throws -> WeizhangMarkList {
        try await client.get("/weizhang/marks")
    }

    public func removeMark(id: Int) async throws {
        try await client.delete("/weizhang/marks/\(id)")
    }

    public func clearMarks(upTo: Int) async throws -> Int {
        let result: WeizhangClearResult = try await client.delete(
            "/weizhang/marks", query: [URLQueryItem(name: "up_to", value: String(upTo))])
        return result.deleted
    }

    public func reportMarks(deviceID: String, records: [WeizhangReportRecord]) async throws -> WeizhangReportResult {
        try await client.post(
            "/weizhang/marks/report",
            body: try .json(WeizhangReportRequest(deviceID: deviceID, records: records)),
            options: RequestOptions(timeout: Self.reportTimeout))
    }

    public func createUpload(_ input: WeizhangUploadInput) async throws -> WeizhangUploadSession {
        try await client.post("/weizhang/uploads", body: try .json(input))
    }

    public func upload(id: String) async throws -> WeizhangUploadSession {
        try await client.get("/weizhang/uploads/\(URLEncoding.encode(id))")
    }

    public func putChunk(id: String, index: Int, bytes: Data) async throws -> WeizhangUploadSession {
        try await client.put(
            "/weizhang/uploads/\(URLEncoding.encode(id))/chunks/\(index)", body: .bytes(bytes),
            options: RequestOptions(timeout: Self.chunkTimeout))
    }

    public func deleteUpload(id: String) async throws {
        try await client.delete("/weizhang/uploads/\(URLEncoding.encode(id))")
    }

    public func recognizeFrame(jpeg: Data) async throws -> WeizhangFrameResult {
        try await client.post(
            "/weizhang/recognize/frame", body: .bytes(jpeg, contentType: "image/jpeg"),
            options: RequestOptions(timeout: Self.recognizeTimeout))
    }

    public func recognizePlate(image: Data, contentType: String) async throws -> WeizhangPlateResult {
        try await client.post(
            "/weizhang/recognize/plate", body: .bytes(image, contentType: contentType),
            options: RequestOptions(timeout: Self.recognizeTimeout))
    }

    public func locate(_ point: WeizhangLatLng, from system: WeizhangCoordinateSystem) async throws -> WeizhangPlace {
        try await client.get(WeizhangGeo.locatePath, query: WeizhangGeo.locateQuery(point, from: system))
    }

    public func createReport(_ meta: WeizhangReportMeta, shots: [Data]) async throws -> WeizhangReport {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var form = MultipartForm()
        form.append(name: "meta", value: String(decoding: try encoder.encode(meta), as: UTF8.self))
        for (index, jpeg) in shots.enumerated() {
            form.append(
                name: "shot\(index + 1)", filename: "shot-\(index + 1).jpg", contentType: "image/jpeg", data: jpeg)
        }
        return try await client.post("/weizhang/reports", body: .multipart(form), options: .upload)
    }
}
