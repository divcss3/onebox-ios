import OneBoxCore
import OneBoxDesign
import SwiftUI

/// StatusCardView 是页面顶上的状态卡：已连接的字样、最近一次读到的时刻，以及内核的版本、端口与控制接口。
/// Web 靠顶栏的内核行说明在线，手机上没有那一行，所以这里多一个文字徽标；只有在线才会走到这张卡。
struct StatusCardView: View {
    let state: ClashState
    let updatedAt: Date?

    @ScaledMetric(relativeTo: .title2) private var dotSize = 10.0

    private var badge: some View {
        HStack(spacing: Spacing.sm) {
            Circle()
                .fill(Color.success)
                .frame(width: dotSize, height: dotSize)
                .accessibilityHidden(true)
            Text(ClashMessages.connected)
                .font(Typography.title)
                .foregroundStyle(.ink)
        }
    }

    @ViewBuilder private var stamp: some View {
        if let updatedAt {
            Text(ClashMessages.updatedAt(Format.clock(updatedAt)))
                .font(Typography.rowDetail.monospacedDigit())
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("clash.updatedAt")
        }
    }

    var body: some View {
        GroupedSection {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                // 无障碍字号下时刻挤不进同一行，换到徽标下面。
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        badge
                        Spacer(minLength: Spacing.sm)
                        stamp
                    }
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        badge
                        stamp
                    }
                }
                kernel
            }
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("clash.statusCard")
    }

    /// kernel 是内核的版本、端口与控制接口：标准字号下版本与端口一行、控制接口一行；
    /// 大字号下两行也放不下，就一项一行，免得网址与「混合端口」这样的词被拦腰折断。
    @ViewBuilder private var kernel: some View {
        if !state.kernelParts.isEmpty {
            ViewThatFits(in: .horizontal) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    if !state.kernelSummary.isEmpty { Text(state.kernelSummary) }
                    if !state.controllerLine.isEmpty { Text(state.controllerLine) }
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    ForEach(state.kernelParts, id: \.self) { Text($0) }
                }
            }
            .font(Typography.rowDetail)
            .foregroundStyle(.inkSoft)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("clash.kernel")
        }
    }
}
