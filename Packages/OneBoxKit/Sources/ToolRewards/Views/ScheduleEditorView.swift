import OneBoxDesign
import SwiftUI

/// ScheduleEditorView 是「定时运行」的修改弹层：开启或关闭、北京时间的开始与结束整点；取消在左上、保存计划在右上。
/// 关闭时两个整点是灰的，服务器保留上次存的时间段。
struct ScheduleEditorView: View {
    let model: ScheduleEditorModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    OneBoxCard {
                        VStack(alignment: .leading, spacing: Spacing.lg) {
                            modePicker(model)
                            hours(model)
                            Text(RewardsMessages.scheduleNote)
                                .font(Typography.rowDetail)
                                .foregroundStyle(.inkSoft)
                            if let failure = model.failure {
                                InlineAlert(message: failure)
                                    .accessibilityElement(children: .contain)
                                    .accessibilityIdentifier("rewards.schedule.failure")
                                    .id(ScheduleEditorModel.Place.failure)
                            }
                        }
                    }
                    .padding(Spacing.lg)
                }
                // 大字号下内容比屏幕长，错误写在看不见的地方等于没写：出错就滚到那里。
                .onChange(of: model.attention) { _, beacon in
                    guard let beacon else { return }
                    withAnimation(reduceMotion ? nil : Motion.standard()) {
                        proxy.scrollTo(beacon.place, anchor: .center)
                    }
                }
            }
            .background(Token.canvas)
            .navigationTitle(RewardsMessages.scheduleTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(RewardsMessages.cancel) { dismiss() }
                        .disabled(model.isSaving)
                        .accessibilityIdentifier("rewards.schedule.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.isSaving {
                        ProgressView()
                            .accessibilityIdentifier("rewards.schedule.saving")
                    } else {
                        Button(RewardsMessages.saveSchedule) { submit() }
                            .accessibilityIdentifier("rewards.schedule.submit")
                    }
                }
            }
        }
        .interactiveDismissDisabled(model.isSaving)
        // 校验没过给一下警告、提交失败给一下失败的触觉：滚到出错的位置时人不一定看着那里。
        .haptic(trigger: model.attention) { _, new in
            guard let new else { return nil }
            return new.place == .failure ? .error : .warning
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rewards.scheduleEditor")
    }

    private func submit() {
        Task {
            if await model.submit() { dismiss() }
        }
    }

    // MARK: 开关

    /// modePicker 对应 Web 的分段控件；分段控件的字号不跟着系统字号放大，无障碍字号下改成点开的菜单。
    private func modePicker(_ model: ScheduleEditorModel) -> some View {
        @Bindable var model = model
        let picker = Picker(RewardsMessages.scheduleTitle, selection: $model.isOn) {
            Text(RewardsMessages.modeOn).tag(true)
            Text(RewardsMessages.modeOff).tag(false)
        }
        .accessibilityIdentifier("rewards.schedule.mode")
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(RewardsMessages.scheduleTitle)
                .font(Typography.rowDetail.weight(.medium))
                .foregroundStyle(.ink)
            if typeSize.isAccessibilitySize {
                picker.pickerStyle(.menu)
            } else {
                picker.pickerStyle(.segmented)
            }
        }
    }

    // MARK: 时间段

    /// hours 把两个整点并排放；字号放大后并排放不下（「12 点」会折成两行），改成上下排。
    /// 不用 `ViewThatFits`：它按文字不折行时的宽度判断，选中并排后文字还是被挤得折行。
    @ViewBuilder
    private func hours(_ model: ScheduleEditorModel) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                start(model)
                end(model)
            }
        } else {
            HStack(alignment: .top, spacing: Spacing.md) {
                start(model)
                end(model)
            }
        }
    }

    private func start(_ model: ScheduleEditorModel) -> some View {
        @Bindable var model = model
        return HourSelect(
            label: RewardsMessages.startHourLabel, selection: $model.startHour,
            options: ScheduleEditorModel.startOptions, error: nil, identifier: "rewards.schedule.start"
        )
        .disabled(!model.isOn)
    }

    private func end(_ model: ScheduleEditorModel) -> some View {
        @Bindable var model = model
        return HourSelect(
            label: RewardsMessages.endHourLabel, selection: $model.endHour, options: ScheduleEditorModel.endOptions,
            error: model.rangeError, identifier: "rewards.schedule.end"
        )
        .disabled(!model.isOn)
        .id(ScheduleEditorModel.Place.range)
    }
}

/// HourSelect 是一个整点的下拉选择：标签在上，框里是当前的整点，点开是系统菜单，错误写在框下面。
/// 外观与 `OneBoxTextField` 的框一致（实色底、`inkMuted` 的边、出错变红），整个框都能点。
private struct HourSelect: View {
    let label: String
    @Binding var selection: Int
    let options: [HourOption]
    let error: String?
    let identifier: String

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.displayScale) private var displayScale

    private var current: String {
        options.first { $0.value == selection }?.label ?? RewardsMessages.hourLabel(selection)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .font(Typography.rowDetail.weight(.medium))
                .foregroundStyle(.ink)
            Menu {
                Picker(label, selection: $selection) {
                    ForEach(options) { option in
                        Text(option.label).tag(option.value)
                    }
                }
            } label: {
                HStack(spacing: Spacing.sm) {
                    Text(current)
                        .foregroundStyle(.ink)
                    Spacer(minLength: Spacing.sm)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote)
                        .foregroundStyle(.inkMuted)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Spacing.md)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
                .background(
                    isEnabled ? Token.surface : Token.shade.opacity(0.04), in: .rect(cornerRadius: Radius.control)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .strokeBorder(error == nil ? Token.inkMuted : Token.danger, lineWidth: max(1 / displayScale, 1))
                }
                .contentShape(Rectangle())
            }
            .opacity(isEnabled ? 1 : 0.6)
            .accessibilityLabel(label)
            .accessibilityValue(current)
            .accessibilityIdentifier(identifier)
            if let error {
                Text(error)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("\(identifier).error")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
