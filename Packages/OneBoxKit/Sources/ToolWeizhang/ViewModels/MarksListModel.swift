import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// MarksNotice 是「打点记录」弹层里的一行提示，三种性质：全部成功是 `ok`，有保留是 `warn`，失败是 `error`。
/// 它写在弹层里而不用 `ToastCenter`：成功、有保留、失败三种结果都在弹层里就地看到。
public struct MarksNotice: Equatable, Sendable {
    public enum Kind: Sendable, Equatable {
        case ok
        case warn
        case error
    }

    public let kind: Kind
    public let text: String

    public init(_ kind: Kind, _ text: String) {
        self.kind = kind
        self.text = text
    }
}

/// MarksListModel 是「打点记录」弹层里云服务那份列表的状态，逻辑对应 Web 的 `MarksDialog.vue`：
/// 每次打开重新读，删一条不需要确认（一条打点只是个时刻，设备上还留着对应的视频，点错了再按一次遥控器就有了），
/// 清空要点两次，而且只清到页面看见的最大编号：对话框开着时遥控器照样会按，之后才到的记录用户没见过，不能跟着被清掉。
@MainActor @Observable
public final class MarksListModel {
    public private(set) var state: LoadState<[WeizhangMark]> = .loading
    /// refreshFailed 为真时，列表是旧的：这一次刷新没成功，但上一次取到的内容仍然可用。
    public private(set) var refreshFailed = false
    public private(set) var refreshing = false
    /// busyID 是正在删的那一条（云服务给的编号，从 1 起，0 是没有）。
    public private(set) var busyID = 0
    public private(set) var clearing = false
    public var confirmingClear = false
    public private(set) var notice: MarksNotice?

    private let api: any WeizhangMarksAPI
    /// run 每次读取领一个号：弹窗关了又开、或又点了刷新之后，迟到的旧回答不能盖掉新的。
    private var run = 0

    public init(api: any WeizhangMarksAPI) {
        self.api = api
    }

    public var marks: [WeizhangMark] { state.value ?? [] }

    /// newestID 是页面此刻看见的最大编号：清空只清到它。
    public var newestID: Int { marks.map(\.id).max() ?? 0 }

    public var canClear: Bool { !marks.isEmpty }

    /// load 读一遍；已经有列表时刷新失败，旧列表照样可用，只提示一声，一直没取到过才整块显示失败。
    public func load() async {
        run += 1
        let mine = run
        refreshing = true
        let result: Result<[WeizhangMark], any Error>
        do {
            result = .success(try await api.marks().records)
        } catch {
            result = .failure(error)
        }
        guard mine == run else { return }
        refreshFailed = state.finish(result)
        refreshing = false
    }

    /// retry 是点了失败提示上的「重试」：先回到「正在加载…」再读。
    public func retry() async {
        state.restart()
        await load()
    }

    /// close 是弹层关了：还在路上的读取作废。
    public func close() {
        run += 1
        refreshing = false
    }

    public func remove(_ mark: WeizhangMark) async {
        guard busyID == 0, !clearing else { return }
        busyID = mark.id
        notice = nil
        defer { busyID = 0 }
        do {
            try await api.removeMark(id: mark.id)
            drop(mark.id)
        } catch let error as ApiError where error.status == 404 {
            // 别处（另一个页面）已经删掉了：列表里不该再有它，用户要的结果已经有了，不必提示。
            drop(mark.id)
        } catch {
            notice = MarksNotice(.error, describeError(error))
        }
    }

    public func clearAll() async {
        guard !clearing else { return }
        clearing = true
        notice = nil
        var cleared = false
        do {
            let deleted = try await api.clearMarks(upTo: newestID)
            notice = MarksNotice(.ok, WeizhangMessages.marksCleared(deleted))
            cleared = true
        } catch {
            notice = MarksNotice(.error, describeError(error))
        }
        clearing = false
        confirmingClear = false
        // 重新读一遍：清空期间新到的几条还在，列表里要有。
        if cleared { await load() }
    }

    private func drop(_ id: Int) {
        if case .loaded(let list) = state { state = .loaded(list.filter { $0.id != id }) }
    }
}
