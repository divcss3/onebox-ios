import Foundation
import Observation
import OneBoxCore

/// RecordListModel 是「受理中」「审核通过」「审核未通过」三个标签里的上游举报记录，逻辑对应 Web 的 `RecordList.vue`：
/// 一次取一页（服务器定每页几条），滚到末尾再取下一页；换标签、资料补全或点「刷新」就从第一页重新开始，
/// 旧一轮迟到的回答不会写进新的列表。三个标签共用这一个模型，一次只看其中一个。
@MainActor @Observable
public final class RecordListModel {
    public enum Phase: Equatable, Sendable {
        case loading
        case ready
        case failed(String)
    }

    public enum MoreState: Equatable, Sendable {
        case idle
        case loading
        case failed(String)
    }

    /// status 是正在看的那一类：上游的状态码 `0`、`3`、`4`。
    public private(set) var status = "0"
    /// ready 说举报人资料里查询要的几项都填了；没填就不去问上游，只提示去补。
    public private(set) var ready = false
    public private(set) var items: [WeizhangRecordItem] = []
    /// page 是已经取到的最后一页；`hasMore` 是「这一页满了，后面可能还有」。
    public private(set) var page = 0
    public private(set) var hasMore = false
    public private(set) var phase: Phase = .loading
    public private(set) var more: MoreState = .idle
    public private(set) var counts: WeizhangRecordCounts?
    /// viewingID 是正在看详情的那条记录；换了标签或刷新（重新从第一页开始）时收起。
    public private(set) var viewingID: String?
    /// onCounts 在每取到一页之后被调用：上游随每一页给的三类计数，页面把它们写在标签的角标上。
    @ObservationIgnored public var onCounts: (@MainActor (WeizhangRecordCounts) -> Void)?

    private let api: any WeizhangRecordsAPI
    private let gate = LatestGate()
    /// run 是这一轮的票：每次重新开始换一张，旧的一轮迟到的回答不写进新的列表。
    private var run: LatestGate.Ticket

    public init(api: any WeizhangRecordsAPI) {
        self.api = api
        run = gate.begin()
    }

    /// viewing 是此刻该显示详情的那条记录：它在列表里、而且本地还留着对应的举报（视频与截图在本地）才有。
    public var viewing: WeizhangRecordItem? {
        guard let viewingID else { return nil }
        return items.first { $0.id == viewingID && $0.local != nil }
    }

    /// showDetail 打开一条记录的详情；本地没留着对应举报的记录没有详情。
    public func showDetail(_ record: WeizhangRecordItem) {
        guard record.local != nil else { return }
        viewingID = record.id
    }

    /// closeDetail 收起详情。
    public func closeDetail() {
        viewingID = nil
    }

    /// total 是正在看的这一类一共有几条；上游的计数还没来、或状态码不认识时是 nil。
    public var total: Int? {
        guard let counts else { return nil }
        switch status {
        case "0": return counts.pending
        case "3": return counts.success
        case "4": return counts.failed
        default: return nil
        }
    }

    /// restart 从第一页重新开始，并等第一页取完；`status` 与 `ready` 不给就沿用原来的。
    /// 调用方是视图的 `.task(id:)`：它在标签换掉或视图离开时被取消，取消之后迟到的回答一概丢掉。
    public func restart(status: String? = nil, ready: Bool? = nil) async {
        run = gate.begin()
        if let status { self.status = status }
        if let ready { self.ready = ready }
        items = []
        viewingID = nil
        page = 0
        hasMore = false
        more = .idle
        counts = nil
        guard self.ready else { return }
        phase = .loading
        await loadFirst(run)
    }

    /// loadMore 取下一页；已经在取、或没有更多时什么也不做。失败不会自动再试，由用户点「重试」。
    public func loadMore() async {
        guard ready, phase == .ready, hasMore, more != .loading else { return }
        let ticket = run
        let requested = page + 1
        more = .loading
        do {
            let result = try await api.records(status: status, page: requested)
            guard accepts(ticket) else { return }
            adopt(result, requested: requested)
            more = .idle
        } catch {
            guard accepts(ticket) else { return }
            more = .failed(describeError(error))
        }
    }

    /// cancel 让正在飞的请求作废：标签切回「待提交」时记录列表不再需要它们。
    public func cancel() {
        run = gate.begin()
    }

    private func loadFirst(_ ticket: LatestGate.Ticket) async {
        do {
            let result = try await api.records(status: status, page: 1)
            guard accepts(ticket) else { return }
            adopt(result, requested: 1)
            phase = .ready
        } catch {
            guard accepts(ticket) else { return }
            phase = .failed(describeError(error))
        }
    }

    private func accepts(_ ticket: LatestGate.Ticket) -> Bool {
        !Task.isCancelled && gate.isCurrent(ticket)
    }

    /// adopt 把一页接在后面。记录会因新举报的出现在页与页之间挪动，同一条可能出现在两页里：按编号去重，否则列表里同一个编号用两次，界面会乱掉。
    private func adopt(_ result: WeizhangRecordsPage, requested: Int) {
        var known = Set(items.map(\.id))
        for item in result.items where known.insert(item.id).inserted {
            items.append(item)
        }
        page = requested
        hasMore = result.hasMore
        counts = result.counts
        onCounts?(result.counts)
    }
}
