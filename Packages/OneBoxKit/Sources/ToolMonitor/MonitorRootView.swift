import OneBoxCore
import OneBoxDesign
import SwiftUI

/// MonitorRootView 是「服务器监控」的根视图：等外壳放进 `ToolContext` 之后才有内容。
public struct MonitorRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                MonitorPage(context: context)
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.monitor.root")
    }
}

/// MonitorPage 是整页：顶部状态胶囊（点开服务器规格）、读取失败与过期提示，然后是核心状态、趋势详情与环境能耗；
/// 电源在导航栏右侧。页面骨架只关心「读到过没有」、失败原因与选中的趋势指标；每秒一变的读数与曲线由各节自己读。
private struct MonitorPage: View {
    @State private var model: MonitorViewModel
    @State private var powerModel: PowerViewModel
    @State private var metric: MetricId = .cpu
    @State private var specsOpen = false
    private let caseAPI: any CaseAPI
    private let meterAPI: any MeterAPI
    private let context: ToolContext

    init(context: ToolContext) {
        let api = LiveMonitorAPI(client: context.api)
        _model = State(initialValue: MonitorViewModel(api: api))
        _powerModel = State(initialValue: PowerViewModel(api: api, context: context))
        caseAPI = api
        meterAPI = LiveMeterAPI(client: context.api)
        self.context = context
    }

    var body: some View {
        PageScaffold {
            MachinePillView(model: model) { specsOpen = true }
            FailureBannerView(model: model)
            if !model.hasSnapshot, model.failure.isEmpty { MonitorPlaceholder() }
            if model.hasSnapshot {
                StaleNoteView(model: model)
                VStack(alignment: .leading, spacing: Spacing.md) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        GroupedHeader(MonitorMessages.overviewTitle)
                            .accessibilityIdentifier("monitor.overviewHeader")
                        Spacer(minLength: Spacing.sm)
                        LiveBadgeView(isLive: model.range == .live)
                    }
                    OverviewSectionView(model: model, metric: $metric)
                }
                TrendSectionView(model: model, metric: $metric)
                EnvironmentSectionView(meterAPI: meterAPI, caseAPI: caseAPI)
            }
        }
        .sheet(isPresented: $specsOpen) {
            ServerSpecsSheet(model: model)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PowerToolbarView(model: powerModel)
            }
        }
        .refreshable { await model.refresh() }
        // 只在看得见的时候干活：被别的标签盖住或 App 进了后台就歇着，回来补读一次；整个页面被换掉时视图模型随之释放，轮询跟着停。
        .onToolRunning(start: { model.start() }, pause: { model.pause() }, resume: { model.resume() })
    }
}

/// MachinePillView 是页面顶上的状态胶囊：主机名、在线时长与系统，点开「服务器规格」。
/// 读到快照之前什么也不写，免得先显示一句通用的话再换掉。
private struct MachinePillView: View {
    let model: MonitorViewModel
    let open: @MainActor () -> Void

    var body: some View {
        if let snapshot = model.snapshot {
            Button {
                open()
            } label: {
                HStack(alignment: .center, spacing: Spacing.sm) {
                    Circle()
                        .fill(Token.success)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    HStack(spacing: 0) {
                        Text(snapshot.host.hostname)
                            .font(Typography.note.weight(.semibold))
                            .foregroundStyle(.ink)
                        Text(
                            MonitorMessages.pillRest(
                                online: Format.duration(snapshot.host.uptime),
                                system: MonitorFormat.system(snapshot.host))
                        )
                        .font(Typography.note)
                        .foregroundStyle(.inkSoft)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(Typography.caption.weight(.semibold))
                        .foregroundStyle(.inkMuted)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: Metrics.minTapTarget)
                .background(.surface, in: .rect(cornerRadius: Radius.control))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .strokeBorder(Token.shade.opacity(0.08))
                }
                .contentShape(.rect(cornerRadius: Radius.control))
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(MonitorPresentation.specsLabel(snapshot.host))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("monitor.machine")
        }
    }
}

/// LiveBadgeView 是「核心状态」标题右边的实时标记：切到非实时范围时变淡。
private struct LiveBadgeView: View {
    let isLive: Bool

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Circle()
                .fill(Token.success)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(MonitorMessages.liveBadge)
                .font(Typography.caption.weight(.medium))
                .foregroundStyle(Token.success)
        }
        .opacity(isLive ? 1 : 0.5)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("monitor.liveBadge")
    }
}

/// ServerSpecsSheet 是顶部状态胶囊点开的「服务器规格」弹层：七行读数的名称与值。
private struct ServerSpecsSheet: View {
    let model: MonitorViewModel
    @Environment(\.dismiss) private var dismiss

    private var rows: [SpecRow] {
        model.snapshot.map(MonitorPresentation.specs) ?? []
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    if model.snapshot != nil {
                        OneBoxCard {
                            VStack(spacing: 0) {
                                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                                    if index > 0 { Divider() }
                                    HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                                        Text(row.label)
                                            .font(Typography.rowDetail)
                                            .foregroundStyle(.inkSoft)
                                        Spacer(minLength: Spacing.sm)
                                        Text(row.value)
                                            .font(Typography.rowDetail.weight(.medium))
                                            .monospacedDigit()
                                            .foregroundStyle(.ink)
                                            .multilineTextAlignment(.trailing)
                                    }
                                    .padding(.vertical, Spacing.sm)
                                    .accessibilityElement(children: .combine)
                                    .accessibilityIdentifier("monitor.specs.row.\(row.id)")
                                }
                            }
                        }
                    }
                }
                .padding(Spacing.lg)
            }
            .background(.canvas)
            .navigationTitle(MonitorMessages.specsTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("monitor.specs.sheet")
    }
}

/// FailureBannerView 是读失败的提示：已经读到过就是「刷新失败」，旧的内容照常显示；一次都没读到过是「无法读取服务器指标」。
/// 轮询会继续重试，「重试」只是不想等下一秒。
private struct FailureBannerView: View {
    let model: MonitorViewModel

    var body: some View {
        if !model.failure.isEmpty {
            InlineAlert(
                title: model.hasSnapshot ? MonitorMessages.refreshFailureTitle : MonitorMessages.loadFailureTitle,
                message: MonitorMessages.retryNote(model.failure)
            ) {
                Task { await model.refresh() }
            }
        }
    }
}

/// StaleNoteView 在服务器停止采样时提醒读数可能过期：几秒的延迟不算。
/// 它是页面顶上的一块淡橙底提示（和读失败的淡红底同一类），不是读数卡，所以不用 `surface`。
private struct StaleNoteView: View {
    let model: MonitorViewModel

    var body: some View {
        if let snapshot = model.snapshot, let note = MonitorPresentation.staleNote(snapshot) {
            StaleNote(note, identifier: "monitor.stale")
        }
    }
}
