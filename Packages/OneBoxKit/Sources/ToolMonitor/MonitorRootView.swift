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

/// MonitorPage 是整页：读取失败与过期的提示，然后是资源概览、趋势、机箱、电量与明细；电源在导航栏右侧。
/// 页面骨架只关心「读到过没有」与失败原因；每秒一变的读数与曲线由各节自己读视图模型，所以骨架不会每秒重画。
private struct MonitorPage: View {
    @State private var model: MonitorViewModel
    @State private var powerModel: PowerViewModel
    private let processes: any ProcessAPI
    private let caseSensor: any CaseAPI
    private let meter: any MeterAPI
    private let context: ToolContext

    init(context: ToolContext) {
        let api = LiveMonitorAPI(client: context.api)
        _model = State(initialValue: MonitorViewModel(api: api))
        _powerModel = State(initialValue: PowerViewModel(api: api, context: context))
        processes = api
        caseSensor = api
        meter = LiveMeterAPI(client: context.api)
        self.context = context
    }

    var body: some View {
        PageScaffold {
            FailureBannerView(model: model)
            if !model.hasSnapshot, model.failure.isEmpty { MonitorPlaceholder() }
            if model.hasSnapshot {
                StaleNoteView(model: model)
                // 机器说明是四张读数卡的小标题：写明它们说的是哪一台。
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    MachineLineView(model: model)
                    OverviewSectionView(model: model)
                }
                TrendsSectionView(model: model)
                // 机箱与电量是折叠的：展开才造它们的视图模型、才向服务器要数据。
                CaseSectionView(api: caseSensor)
                MeterSectionView(api: meter)
                DetailsSectionView(model: model, processes: processes)
            }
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

/// MachineLineView 是概览上方说这台机器的一行；读到之前什么都不写，免得先显示一句通用的话再换掉。
private struct MachineLineView: View {
    let model: MonitorViewModel

    var body: some View {
        if let snapshot = model.snapshot {
            GroupedHeader(MonitorPresentation.machine(snapshot.host))
                .padding(.horizontal, Spacing.lg)
                .accessibilityIdentifier("monitor.machine")
        }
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
