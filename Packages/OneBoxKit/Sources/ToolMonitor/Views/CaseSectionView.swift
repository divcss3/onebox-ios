import OneBoxCore
import OneBoxDesign
import SwiftUI

/// FoldedTitleView 是折叠节的标题：分组外的小标题（`GroupedHeader`），一行写标题与一句说明，放不下（大字号、窄屏）自然折行。
struct FoldedTitleView: View {
    let title: String
    let subtitle: String

    var body: some View {
        GroupedHeader("\(title) \(subtitle)")
            .multilineTextAlignment(.leading)
    }
}

/// CaseSectionView 是折叠的「机箱温度」：收起时曲线不在视图里，也就不轮询、不向服务器要数据。
struct CaseSectionView: View {
    let api: any CaseAPI

    var body: some View {
        DisclosureSection(identifier: "monitor.case", headerInset: Spacing.lg) { _ in
            FoldedTitleView(title: CaseMessages.title, subtitle: CaseMessages.subtitle)
        } content: {
            CaseContentView(api: api)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.caseSection")
    }
}

/// CaseContentView 是展开后的内容：范围、传感器状态与此刻的读数，以及温度与湿度两张曲线。
/// 它出现时才造视图模型并开始轮询；折叠或离开页面时视图模型随之释放，轮询跟着停。
private struct CaseContentView: View {
    @State private var model: CaseViewModel

    init(api: any CaseAPI) {
        _model = State(initialValue: CaseViewModel(api: api))
    }

    private var range: Binding<CaseRange> {
        Binding(get: { model.range }, set: { model.select($0) })
    }

    var body: some View {
        // 标题里写明看的是多久：换了范围，图的标题跟着换。
        let window = CasePresentation.window(model.range)
        VStack(alignment: .leading, spacing: Spacing.lg) {
            SegmentedChoice(
                label: CaseMessages.rangeLabel, options: CaseRange.allCases, selection: range,
                title: CasePresentation.label, identifier: "monitor.case.range")
            failureView
            if let note = model.note { StatusNoteView(note: note, identifier: "monitor.case.note") }
            if !model.reading.isEmpty { readingView }
            ChartCardView(
                identifier: "monitor.case.temperature", legendPrefix: "monitor.case.",
                title: CaseMessages.temperatureTitle(window: window), labels: model.labels, series: model.temperature,
                axis: model.temperatureAxis, format: { MonitorFormat.temperature($0) }, loading: !model.hasHistory)
            ChartCardView(
                identifier: "monitor.case.humidity", legendPrefix: "monitor.case.",
                title: CaseMessages.humidityTitle(window: window), labels: model.labels, series: model.humidity,
                axis: model.humidityAxis, format: { MonitorFormat.percent($0) }, loading: !model.hasHistory)
        }
        // 只在看得见的时候干活：服务器监控的标签被切走或 App 进了后台就歇着。
        .onToolRunning(start: { model.start() }, pause: { model.pause() }, resume: { model.resume() })
    }

    /// failureView 是读失败的提示：已经读到过就是「机箱温度刷新失败」，旧的内容照常显示；一次都没读到过是「无法读取机箱温度」。
    @ViewBuilder private var failureView: some View {
        if !model.failure.isEmpty {
            InlineAlert(
                title: model.hasHistory ? CaseMessages.refreshFailureTitle : CaseMessages.loadFailureTitle,
                message: CaseMessages.retryNote(model.failure)
            ) {
                Task { await model.refresh() }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("monitor.case.failure")
        }
    }

    private var readingView: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Text(CaseMessages.nowLabel).foregroundStyle(.inkSoft)
            Text(model.reading)
                .font(Typography.rowDetail.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.ink)
        }
        .font(Typography.rowDetail)
        .padding(.horizontal, Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("monitor.case.reading")
    }
}
