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

/// MonitorHost 是监控页顶部的两个主机标签。
enum MonitorHost: String, CaseIterable, Hashable {
    case linux
    case windows
}

/// MonitorPage 是整页：顶部主机标签、Linux 的状态胶囊（点开服务器规格）、读取失败与过期提示，然后是核心状态、趋势详情与环境能耗；
/// Windows 的页面由 `WindowsMonitorContent` 自己摆。电源在导航栏右侧，随主机切换。
private struct MonitorPage: View {
    @State private var model: MonitorViewModel
    @State private var powerModel: PowerViewModel
    @State private var windowsModel: WindowsViewModel
    @State private var windowsPower: WindowsPowerViewModel
    @State private var macosModel: MacosViewModel
    @State private var host: MonitorHost = .linux
    /// pageRunning 记下页面现在是否看得见（当前标签、前台）；看不见时两个主机都暂停轮询。
    @State private var pageRunning = false
    @State private var metric: MetricId = .cpu
    @State private var specsOpen = false
    private let caseAPI: any CaseAPI
    private let meterAPI: any MeterAPI
    private let context: ToolContext

    init(context: ToolContext) {
        let api = LiveMonitorAPI(client: context.api)
        _model = State(initialValue: MonitorViewModel(api: api))
        _powerModel = State(initialValue: PowerViewModel(api: api, context: context))
        _windowsModel = State(initialValue: WindowsViewModel(api: api))
        _windowsPower = State(initialValue: WindowsPowerViewModel(api: api, context: context))
        _macosModel = State(initialValue: MacosViewModel(api: api, context: context))
        caseAPI = api
        meterAPI = LiveMeterAPI(client: context.api)
        self.context = context
    }

    private func hostTitle(_ value: MonitorHost) -> String {
        switch value {
        case .linux:
            if let hostname = model.snapshot?.host.hostname {
                WindowsMessages.linuxWithName(hostname)
            } else {
                WindowsMessages.linux
            }
        case .windows:
            WindowsMessages.windows
        }
    }

    private func activate(_ target: MonitorHost) {
        switch target {
        case .linux: model.activate()
        case .windows: windowsModel.activate()
        }
    }

    private func deactivate(_ target: MonitorHost) {
        switch target {
        case .linux: model.deactivate()
        case .windows: windowsModel.deactivate()
        }
    }

    var body: some View {
        PageScaffold {
            SegmentedChoice(
                label: WindowsMessages.hostLabel, options: MonitorHost.allCases, selection: $host,
                title: hostTitle, identifier: "monitor.host")
            if host == .linux {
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
                        OverviewSectionView(snapshot: model.snapshot, metric: $metric)
                    }
                    TrendSectionView(model: model, metric: $metric)
                    EnvironmentSectionView(meterAPI: meterAPI, caseAPI: caseAPI)
                }
            } else {
                WindowsMonitorContent(
                    model: windowsModel, macosModel: macosModel, meterAPI: meterAPI, caseAPI: caseAPI)
            }
        }
        .sheet(isPresented: $specsOpen) {
            SpecsSheetView(
                title: MonitorMessages.specsTitle, rows: model.snapshot.map(MonitorPresentation.specs) ?? [],
                identifierPrefix: "monitor.specs.row.")
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if host == .linux {
                    PowerToolbarView(model: powerModel)
                } else {
                    WindowsPowerToolbarView(statusModel: windowsModel, model: windowsPower)
                }
            }
        }
        .refreshable {
            if host == .linux {
                await model.refresh()
            } else {
                await windowsModel.refresh()
            }
        }
        // 只在看得见的时候干活：被别的标签盖住或 App 进了后台就歇着，回来补读一次；
        // 切到另一个主机标签时暂停旧主机的轮询，切回来立刻补读。
        .onToolRunning(
            start: {
                pageRunning = true
                activate(host)
            },
            pause: {
                pageRunning = false
                deactivate(host)
            },
            resume: {
                pageRunning = true
                activate(host)
            }
        )
        .onChange(of: host) { previous, next in
            guard pageRunning else { return }
            deactivate(previous)
            activate(next)
        }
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
                            .font(Typography.rowTitle.weight(.medium))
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
                        .font(Typography.caption.weight(.medium))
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
struct LiveBadgeView: View {
    let isLive: Bool

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Circle()
                .fill(Token.success)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(MonitorMessages.liveBadge)
                .font(Typography.rowDetail.weight(.medium))
                .foregroundStyle(Token.success)
        }
        .opacity(isLive ? 1 : 0.5)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("monitor.liveBadge")
    }
}

/// SpecsSheetView 是顶部状态胶囊点开的规格弹层：Linux 是「服务器规格」七行，Windows 是「Windows 规格」八行。
struct SpecsSheetView: View {
    let title: String
    let rows: [SpecRow]
    let identifierPrefix: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    if !rows.isEmpty {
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
                                    .accessibilityIdentifier(identifierPrefix + row.id)
                                }
                            }
                        }
                    }
                }
                .padding(Spacing.lg)
            }
            .background(.canvas)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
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
