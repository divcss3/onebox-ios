import OneBoxCore
import OneBoxDesign
import SwiftUI

/// BalanceView 是一组顶部的「账户余额」：小标题旁有刷新，下面一张卡片，一对对「名称 数值」，查不到时写原因。
/// 余额是向服务商现查的，所以带着「查询于什么时候」。
struct BalanceView: View {
    let model: BalanceModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            header
            GroupedSection {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    if model.isLoading, model.view == nil, model.failure == nil {
                        Text(SystemMessages.balanceLoading)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                            .accessibilityIdentifier("system.balance.\(model.groupID).loading")
                    }
                    if let failure = model.failure {
                        Text(failure)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.danger)
                            .accessibilityIdentifier("system.balance.\(model.groupID).failure")
                    }
                    if let view = model.view {
                        loaded(view)
                    }
                }
                .padding(Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.balance.\(model.groupID)")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Spacing.md) {
            GroupedHeader(SystemMessages.balanceTitle)
            Spacer(minLength: Spacing.sm)
            OneBoxButton(
                SystemMessages.refresh, systemImage: "arrow.clockwise", variant: .plain, size: .small,
                isLoading: model.isLoading
            ) {
                Task { await model.refresh() }
            }
            .accessibilityLabel(SystemMessages.refreshBalanceLabel(model.title))
            .accessibilityIdentifier("system.balance.\(model.groupID).refresh")
        }
        .padding(.leading, Spacing.lg)
    }

    @ViewBuilder
    private func loaded(_ view: BalancePayload) -> some View {
        if !view.items.isEmpty {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 120), spacing: Spacing.lg, alignment: .topLeading)],
                alignment: .leading, spacing: Spacing.md
            ) {
                ForEach(view.items) { item in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(item.label)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                        Text(item.value)
                            .font(Typography.figure)
                            .foregroundStyle(.ink)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("system.balance.\(model.groupID).item.\(item.label)")
                }
            }
        }
        if !view.message.isEmpty {
            Text(view.message)
                .font(Typography.rowDetail)
                .foregroundStyle(view.state == .failed ? Color.danger : Color.inkSoft)
                .accessibilityIdentifier("system.balance.\(model.groupID).message")
        }
        Text(SystemMessages.checkedAt(Format.dateTime(view.checkedAt)))
            .font(Typography.note)
            .foregroundStyle(.inkSoft)
            .accessibilityIdentifier("system.balance.\(model.groupID).time")
    }
}
