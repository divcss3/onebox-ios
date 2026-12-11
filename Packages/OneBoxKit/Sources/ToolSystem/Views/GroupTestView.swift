import OneBoxCore
import OneBoxDesign
import SwiftUI

/// GroupTestView 是一组底部的「发送测试」：一张卡片，第一行是强调色的操作行，用保存好的设置真做一次，
/// 结果原样写在下面一行，让管理员当场知道配对了没有。
struct GroupTestView: View {
    let model: GroupTestModel

    var body: some View {
        GroupedSection {
            sendRow
            if model.failure != nil || model.view != nil {
                results
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.test.\(model.groupID)")
    }

    private var sendRow: some View {
        GroupedButtonRow(SystemMessages.sendTest, isLoading: model.isSending) {
            Task { await model.send() }
        }
        .accessibilityIdentifier("system.test.\(model.groupID).send")
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if let failure = model.failure {
                Text(failure)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("system.test.\(model.groupID).failure")
            }
            if let view = model.view {
                Text(view.message)
                    .font(Typography.rowDetail)
                    .foregroundStyle(color(view.state))
                    .accessibilityIdentifier("system.test.\(model.groupID).message")
                Text(SystemMessages.testedAt(Format.dateTime(view.checkedAt)))
                    .font(Typography.note)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("system.test.\(model.groupID).time")
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func color(_ state: LookupState) -> Color {
        switch state {
        case .ok: .success
        case .failed: .danger
        case .noKey: .inkSoft
        }
    }
}
