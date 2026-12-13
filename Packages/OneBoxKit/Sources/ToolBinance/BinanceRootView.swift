import OneBoxCore
import OneBoxDesign
import SwiftUI

/// BinanceRootView 是「币安」的根视图：等外壳放进 `ToolContext` 之后才有内容。
public struct BinanceRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                BinancePage(context: context)
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.binance.root")
    }
}

/// BinancePage 是整页：顶部是几条横幅（操作结果不确定、云服务的问题、连接、读取失败），然后是行情卡与两个方向的卡片，
/// 最后是「收益」卡（统计与盈亏日历）。
/// 数据不是最新的时候，卡片仍然摆着最后一次读到的样子，但所有操作都被停用。
private struct BinancePage: View {
    @State private var model: BinanceViewModel
    /// chart 与 cross 是行情卡里 K 线图与金叉死叉订阅的状态：它们与整页的读取互不相干（图展开才读、有自己的节奏），各管各的。
    @State private var chart: BinanceChartModel
    @State private var cross: BinanceCrossModel
    /// history 是日历要的逐日历史：来自本地账本、每分钟读一次，和状态的读取各走各的；累计盈亏一变就立刻补读（见 `onChange`）。
    @State private var history: BinanceHistoryModel

    init(context: ToolContext) {
        let api = LiveBinanceAPI(client: context.api)
        _model = State(initialValue: BinanceViewModel(api: api, toasts: context.toasts))
        _chart = State(initialValue: BinanceChartModel(api: api))
        _cross = State(initialValue: BinanceCrossModel(api: api))
        _history = State(initialValue: BinanceHistoryModel(api: api))
    }

    var body: some View {
        PageScaffold {
            banners
            if model.isLoading {
                BinancePlaceholder()
            }
            if let shown = model.shown {
                MarketCardView(presentation: BinanceMarketPresentation(shown), chart: chart, cross: cross)
                // 两个方向各一张卡片，依次排下来；手上有仓位的那一边先出现，换位时用弹簧挪过去。
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    ForEach(model.order, id: \.self) { side in
                        SideCardView(state: shown, side: side, busy: model.busy, handlers: handlers)
                    }
                }
                .animated(value: model.order)
            }
            // 统计和日历来自本地账本：云服务连不上、状态读不到时也在；三样都没有才不摆。
            if model.shown != nil || model.stats != nil || history.history != nil {
                StatsCardView(stats: model.stats, history: history.history)
            }
        }
        .refreshable { await refreshAll() }
        // 只在看得见的时候干活：被别的标签盖住或 App 进了后台就歇着，回来补读一次；整个页面被换掉时视图模型随之释放，轮询跟着停。
        .onToolRunning(
            start: {
                model.start()
                history.start()
            },
            pause: {
                model.pause()
                history.pause()
                chart.pause()
            },
            resume: {
                model.resume()
                history.resume()
                chart.resume()
            }
        )
        // 累计盈亏变了，说明有新的流水进了账本（平仓、手续费、资金费）：日历马上重读，不等下一轮。
        .onChange(of: model.stats?.total.pnl) { _, total in
            if let total { history.noteTotal(total) }
        }
        // 行情卡顶部的价格每秒一变，图的 K 线隔几秒才读一回：把顶部的价格交给图叠在最后一根上，两处才是同一个数。
        .onChange(of: liveQuote, initial: true) { _, quote in
            chart.setLive(quote)
        }
    }

    /// liveQuote 是行情卡顶部的最新成交价，连同云服务读到它的时刻；还没有行情时是 nil。
    private var liveQuote: BinanceLiveQuote? {
        guard let state = model.state, let market = state.market else { return nil }
        return BinanceLiveQuote(last: market.last, observedAt: state.observedAt)
    }

    /// refreshAll 同时读状态与历史并等两个都读完：下拉刷新与「重试」走它，与 Web 的 `retry` 一致。
    private func refreshAll() async {
        async let state: Void = model.refresh()
        async let ledger: Void = history.refresh()
        _ = await (state, ledger)
    }

    // MARK: 下单

    /// handlers 把方向卡上的操作交给视图模型。操作要等云服务回话（最长 45 秒），所以放进一个新任务里，不卡住点按；
    /// 同一时间只有一件操作在途，重复点按会被视图模型挡掉。
    private var handlers: BinanceActionHandlers {
        BinanceActionHandlers(
            open: { request in Task { await model.open(request) } },
            add: { request in Task { await model.add(request) } },
            cancel: { request in Task { await model.cancel(request) } },
            setTp: { request in Task { await model.setTp(request) } },
            close: { request in Task { await model.close(request) } })
    }

    // MARK: 横幅

    private var retry: BinanceBannerView.Action {
        BinanceBannerView.Action(title: BinanceMessages.retry, identifier: "binance.retry") {
            Task { await refreshAll() }
        }
    }

    @ViewBuilder private var banners: some View {
        // 「不确定」排在最前：它要人去核对币安，比别的提示都要紧；吐司几秒就消失，所以它要一直留着，直到点「知道了」。
        if !model.uncertain.isEmpty {
            BinanceBannerView(
                identifier: "binance.uncertain", title: BinanceMessages.uncertainTitle, message: model.uncertain,
                action: BinanceBannerView.Action(
                    title: BinanceMessages.acknowledge, identifier: "binance.uncertain.dismiss"
                ) {
                    model.dismissUncertainty()
                })
        }
        if let problem = model.shown?.problem {
            BinanceBannerView(
                identifier: "binance.problem", title: BinanceMessages.problemTitle, message: problem.message)
        }
        if let link = model.link, link.status != BinanceLink.ok {
            // iOS 的工具之间不互相跳转，所以没有 Web 里的「去系统管理」：云服务的地址与密钥在「系统管理」的「币安」组，
            // 说明里写着该去哪里改。
            BinanceBannerView(
                identifier: "binance.link", title: BinanceMessages.linkTitle, message: link.message,
                note: model.shown == nil ? nil : BinanceMessages.linkStale, action: retry)
        }
        if !model.failure.isEmpty {
            BinanceBannerView(
                identifier: "binance.failure",
                title: model.shown == nil ? BinanceMessages.failureTitleEmpty : BinanceMessages.failureTitleStale,
                message: BinanceMessages.failure(model.failure, hasData: model.shown != nil), action: retry)
        }
    }
}
