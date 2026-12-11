import OneBoxCore
import OneBoxDesign
import SwiftUI

/// MeterSectionView 是折叠的「电量」：收起时曲线与柱图不在视图里，也就不轮询、不向服务器要数据。
struct MeterSectionView: View {
    let api: any MeterAPI

    var body: some View {
        DisclosureSection(identifier: "monitor.meter", headerInset: Spacing.lg) { _ in
            FoldedTitleView(title: MeterMessages.title, subtitle: MeterMessages.subtitle)
        } content: {
            MeterContentView(api: api)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.meterSection")
    }
}

/// MeterContentView 是展开后的内容：接收口与插座的状态、三个读数、12 小时功率曲线与用电量柱图。
/// 它出现时才造视图模型并开始轮询；折叠或离开页面时视图模型随之释放，两条轮询跟着停。
private struct MeterContentView: View {
    @State private var model: MeterViewModel

    init(api: any MeterAPI) {
        _model = State(initialValue: MeterViewModel(api: api))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            failureView
            if let status = model.status {
                StatusNoteView(note: Electricity.describeMeter(status), identifier: "monitor.meter.note")
            }
            MeterTilesView(status: model.status)
            ChartCardView(
                identifier: "monitor.meter.power", legendPrefix: "monitor.meter.", title: MeterMessages.powerTitle,
                labels: model.labels, series: model.powerSeries, axis: model.powerAxis,
                format: { Electricity.formatWatts($0) }, loading: !model.hasPower)
            UsageCardView(model: model)
        }
        // 只在看得见的时候干活：服务器监控的标签被切走或 App 进了后台就歇着。
        .onToolRunning(start: { model.start() }, pause: { model.pause() }, resume: { model.resume() })
    }

    /// failureView 是读失败的提示：已经读到过就是「电量刷新失败」，旧的内容照常显示；一次都没读到过是「无法读取电量」。
    @ViewBuilder private var failureView: some View {
        if !model.failure.isEmpty {
            InlineAlert(
                title: model.status == nil ? MeterMessages.loadFailureTitle : MeterMessages.refreshFailureTitle,
                message: MeterMessages.retryNote(model.failure)
            ) {
                Task { await model.refreshStatus() }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("monitor.meter.failure")
        }
    }
}

/// MeterTilesView 是三个读数：此刻的功率（带电压电流）、今日与本月的用电量。
/// 做成一张卡里的三行而不是并排三格：手机上「0.512 kWh」这样的读数并排放不下，竖着排在任何字号下都读得全。
private struct MeterTilesView: View {
    let status: MeterStatus?

    private struct Tile: Identifiable {
        let id: String
        let label: String
        let value: String
        let caption: String
    }

    private var tiles: [Tile] {
        let reading = status?.reading
        return [
            Tile(
                id: "power", label: MeterMessages.tilePower,
                value: reading.map { Electricity.formatWatts($0.power) } ?? Format.noFigure,
                caption: reading.map(Electricity.describeElectrical) ?? ""),
            Tile(
                id: "today", label: MeterMessages.tileToday,
                value: status.map { Electricity.formatKWh($0.todayKWh) } ?? Format.noFigure,
                caption: status?.today ?? ""),
            Tile(
                id: "month", label: MeterMessages.tileMonth,
                value: status.map { Electricity.formatKWh($0.monthKWh) } ?? Format.noFigure,
                caption: status.map { Electricity.formatMonth(String($0.today.prefix(7))) } ?? ""),
        ]
    }

    var body: some View {
        OneBoxCard {
            VStack(spacing: 0) {
                ForEach(Array(tiles.enumerated()), id: \.element.id) { index, tile in
                    if index > 0 { Divider() }
                    row(tile)
                }
            }
        }
    }

    private func row(_ tile: Tile) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                label(tile)
                Spacer(minLength: Spacing.sm)
                value(tile)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                label(tile)
                value(tile)
            }
        }
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("monitor.meter.tile.\(tile.id)")
    }

    private func label(_ tile: Tile) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(tile.label)
                .font(Typography.rowDetail.weight(.medium))
                .foregroundStyle(.inkSoft)
            if !tile.caption.isEmpty {
                Text(tile.caption)
                    .font(Typography.note.monospacedDigit())
                    .foregroundStyle(.inkSoft)
            }
        }
    }

    private func value(_ tile: Tile) -> some View {
        Text(tile.value)
            .font(Typography.figure)
            .foregroundStyle(.ink)
    }
}
