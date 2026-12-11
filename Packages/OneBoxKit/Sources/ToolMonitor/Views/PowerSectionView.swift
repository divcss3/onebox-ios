import OneBoxCore
import OneBoxDesign
import SwiftUI

/// PowerSectionView 是重启与关机：两项各一块，先说清后果，再放一个两步按钮。
/// 它不依赖页面上任何一块读数：服务器出了毛病、读不到指标时，正是最想重启它的时候（Web 同）。
struct PowerSectionView: View {
    @State private var model: PowerViewModel
    /// armed 是正在问「确定吗」的那一项：同一时刻只问一个（Web 同），问了另一项，这一项就复原。
    @State private var armed: PowerAction?

    init(api: any PowerAPI, context: ToolContext) {
        _model = State(initialValue: PowerViewModel(api: api, context: context))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            GroupedHeader(PowerMessages.sectionTitle)
                .padding(.horizontal, Spacing.lg)
            OneBoxCard {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    ForEach(PowerAction.allCases) { action in
                        if action != PowerAction.allCases.first { Divider() }
                        row(action)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.power")
    }

    private func row(_ action: PowerAction) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(PowerPresentation.title(action))
                .font(Typography.rowDetail.weight(.semibold))
                .foregroundStyle(.ink)
            // 手机上没有悬停：Web 放在悬停提示里的后果，直接写在页面上。
            Text(PowerPresentation.hint(action))
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            TwoStepButton(
                PowerPresentation.label(action), confirmTitle: PowerPresentation.confirmTitle(action),
                variant: .danger, isLoading: model.sending == action,
                // 问了另一项，这一项就复原：这个值变成真的那一刻，已经进入的确认态作废。
                armedElsewhere: armed != nil && armed != action,
                onArmedChange: { isArmed in
                    if isArmed {
                        armed = action
                    } else if armed == action {
                        armed = nil
                    }
                },
                action: { Task { await model.request(action) } }
            )
            .disabled(model.sending != nil)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.power.\(action.rawValue)")
    }
}
