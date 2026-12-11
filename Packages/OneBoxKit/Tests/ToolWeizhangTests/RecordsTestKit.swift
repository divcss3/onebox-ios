import Foundation
import OneBoxCore
import OneBoxTestSupport

@testable import ToolWeizhang

// MARK: 样例数据（明显是假的；默认值与 `Fixtures/weizhang/records-*.json` 里的夹具同一份）

func sampleRecord(
    _ id: String = "1001", status: String = "0", carNum: String = "粤B11111", location: String = "示例大道 1 号",
    illegalTime: String = "2026-12-06 08:15:30", reportNum: String? = nil, queryCode: String? = nil,
    failureReason: String = "", local: WeizhangReport? = nil
) -> WeizhangRecordItem {
    WeizhangRecordItem(
        id: id, reportNum: reportNum ?? "FX\(id)", queryCode: queryCode ?? "Q\(id)", carNum: carNum,
        carTypeLabel: "蓝牌", reportTypeLabel: "变道不打灯", illegalTime: illegalTime,
        reportTime: "2026-12-06 09:30:12", location: location, description: "", remark: "", status: status,
        failureReason: failureReason, local: local)
}

func sampleCounts(pending: Int = 13, success: Int = 2, failed: Int = 2) -> WeizhangRecordCounts {
    WeizhangRecordCounts(pending: pending, success: success, failed: failed)
}

func samplePage(
    status: String = "0", page: Int = 1, hasMore: Bool = false, counts: WeizhangRecordCounts = sampleCounts(),
    items: [WeizhangRecordItem] = []
) -> WeizhangRecordsPage {
    WeizhangRecordsPage(status: status, page: page, hasMore: hasMore, counts: counts, items: items)
}

/// ScriptedRecordsAPI 是按剧本回答的假接口：每个（状态，页）一份回答，可以停在半路，测试才能在请求在途时换标签或再点一次。
/// 任何测试都不会向真实的上游发请求。
@MainActor
final class ScriptedRecordsAPI: WeizhangRecordsAPI {
    private var results: [String: Result<WeizhangRecordsPage, ApiError>] = [:]
    private var held: Set<String> = []
    private var waiting: [String: [CheckedContinuation<Void, Never>]] = [:]
    /// calls 是收到的请求，按先后排；元素写成 `状态:页`。
    private(set) var calls: [String] = []

    static func key(_ status: String, _ page: Int) -> String { "\(status):\(page)" }

    /// answer 设定某一（状态，页）的回答：不设的请求会得到一个明确的失败。
    func answer(_ page: WeizhangRecordsPage) {
        results[Self.key(page.status, page.page)] = .success(page)
    }

    func fail(status: String, page: Int, _ error: ApiError = networkDown) {
        results[Self.key(status, page)] = .failure(error)
    }

    /// hold 让这一（状态，页）的请求挂起，直到 `release`。
    func hold(status: String, page: Int) { held.insert(Self.key(status, page)) }

    func release(status: String, page: Int) {
        let key = Self.key(status, page)
        held.remove(key)
        let continuations = waiting.removeValue(forKey: key) ?? []
        for continuation in continuations { continuation.resume() }
    }

    func heldCount(status: String, page: Int) -> Int { waiting[Self.key(status, page)]?.count ?? 0 }

    func callCount(status: String, page: Int) -> Int { calls.filter { $0 == Self.key(status, page) }.count }

    func records(status: String, page: Int) async throws -> WeizhangRecordsPage {
        let key = Self.key(status, page)
        calls.append(key)
        // 回答在请求发出的那一刻就定下，挂起期间别人改剧本不影响它。
        let scripted = results[key] ?? .failure(ApiError(status: 500, message: "没有给 \(key) 设剧本"))
        if held.contains(key) {
            await withCheckedContinuation { waiting[key, default: []].append($0) }
            try Task.checkCancellation()
        }
        return try scripted.get()
    }
}
