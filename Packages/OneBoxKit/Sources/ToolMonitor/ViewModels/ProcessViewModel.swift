import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// ProcessViewModel 管进程表的读取、排序与搜索，行为逐条对齐 Web 的 `ProcessTable.vue`。
/// 它只在进程表展开时存在：折叠行收起、视图被移出之后它随之释放，轮询也就停了。每次请求都要让服务器扫一遍 `/proc`，没人看就不该扫。
@MainActor @Observable
public final class ProcessViewModel {
    /// limit 是进程表显示多少行；搜索与排序在服务器上做，所以搜到的结果不会被这个数挡在后面。
    public static let limit = 20
    /// minimumInterval：进程表的刷新不快于这个间隔，每次请求都要让服务器扫一遍 `/proc`，
    /// 比读几个计数器贵得多，而一张按 CPU 排序的表一秒跳一次也读不过来。
    static let minimumInterval: Duration = .seconds(3)
    /// maxQueryLength 与后端的 `maxSearchLength` 一致，后者按字符（Unicode 标量）数算，进程名可以是中文。
    public static let maxQueryLength = 64

    public private(set) var sort: ProcessSort = .cpu
    /// query 是输入框里的原文。
    public private(set) var query = ""
    /// list 是最近一次读到的进程；读到之前是 nil。读失败时保留上一次的，页面写明那是几点的数据。
    public private(set) var list: ProcessList?
    public private(set) var failure = ""
    /// loadedAt 是 `list` 读到的时刻。
    public private(set) var loadedAt: Date?

    let api: any ProcessAPI
    private let clock: any Clock<Duration>
    private let now: @Sendable () -> Date
    private let interval: Duration
    @ObservationIgnored private var polling: PollingLoop?

    /// `pageInterval` 是页面自己的刷新间隔；进程表不会比 `minimumInterval` 更勤。
    public init(
        api: any ProcessAPI, pageInterval: Duration = MonitorViewModel.refreshInterval,
        clock: any Clock<Duration> = ContinuousClock(), now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.api = api
        self.interval = max(pageInterval, Self.minimumInterval)
        self.clock = clock
        self.now = now
    }

    isolated deinit {
        polling?.stop()
    }

    /// applied 是真正发给服务器的搜索词：去掉两头的空白。只在它变了才重新读，输入末尾多敲一个空格不算。
    var applied: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// asked 是此刻该问服务器的条件。
    var asked: ProcessQuery { ProcessQuery(sort: sort, q: applied) }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次。已经在轮询就什么也不做。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: interval, clock: clock) { [weak self] in
            await self?.load()
        }
        polling = loop
        loop.start()
    }

    public func stop() {
        polling?.stop()
        polling = nil
    }

    public func pause() { polling?.pause() }
    public func resume() { polling?.resume() }

    /// refresh 立刻读一次并等它读完：「重试」走它。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    // MARK: 排序与搜索

    /// setSort 换排序，立刻按新的顺序再问一次。返回重读的任务，测试要等它时用。
    @discardableResult
    public func setSort(_ next: ProcessSort) -> Task<Void, Never>? {
        guard next != sort else { return nil }
        sort = next
        return Task { await self.refresh() }
    }

    /// setQuery 记下输入框里的字：最多 `maxQueryLength` 个字符；去掉两头空白之后的搜索词变了才重新问。
    @discardableResult
    public func setQuery(_ text: String) -> Task<Void, Never>? {
        let before = applied
        query = String(String.UnicodeScalarView(text.unicodeScalars.prefix(Self.maxQueryLength)))
        guard applied != before else { return nil }
        return Task { await self.refresh() }
    }

    // MARK: 读取

    /// load 读一次进程。请求期间排序或搜索词又变了，这次的答案就不是人想要的：丢掉，立刻按最新的再问一次。
    /// 所以不管输入多快，同时只有一个请求在途（服务器每次都要扫一遍进程），而且总以最新的那次收尾。
    func load() async {
        while true {
            let question = asked
            do {
                let answer = try await api.processes(question, limit: Self.limit)
                if Task.isCancelled { return }
                if question != asked { continue }
                list = answer
                loadedAt = now()
                if !failure.isEmpty { failure = "" }
            } catch {
                // 离开页面时请求会以各种错误收场，那不是失败。
                if Task.isCancelled || error is CancellationError { return }
                if question != asked { continue }
                failure = describeError(error)
            }
            return
        }
    }
}
