import OneBoxDesign
import SwiftUI

/// DeepSeekFormView 是 DeepSeek 组的专门版式，对齐 Web `DeepSeekForm.vue`。
struct DeepSeekFormView: View {
    @Bindable var group: SettingGroupModel

    private var peakDaysSelection: Set<Int> {
        PeakDays.parse(group.draft(for: "deepseek.peak_days"))
    }

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                if let balance = group.balance {
                    GroupBalanceBarView(model: balance, groupID: group.id)
                }
                apiKeyAndModel
                pricingSection
                peakSection
                if !group.groupError.isEmpty {
                    Text(group.groupError)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.danger)
                        .accessibilityIdentifier("system.group.\(group.id).error")
                }
                GroupFormFooterView(
                    groupID: group.id,
                    showRestore: group.hasDefault,
                    canRestore: group.canRestoreDefault,
                    canSave: group.dirty,
                    saving: group.isSaving,
                    disabled: group.formDisabled,
                    onRestore: { group.restoreDefaults() },
                    onSave: { Task { await group.save() } }
                )
            }
            .padding(Spacing.lg)
            .disabled(group.formDisabled)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.group.\(group.id)")
    }

    private var apiKeyAndModel: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Spacing.lg) {
                keyField
                    .frame(maxWidth: .infinity)
                modelField
                    .frame(maxWidth: .infinity)
            }
            VStack(alignment: .leading, spacing: Spacing.lg) {
                keyField
                modelField
            }
        }
    }

    @ViewBuilder
    private var keyField: some View {
        if let field = group.field(for: "deepseek.api_key") {
            SettingFieldView(group: group, field: field, mono: true)
        }
    }

    @ViewBuilder
    private var modelField: some View {
        if let field = group.field(for: "deepseek.model") {
            SettingFieldView(group: group, field: field)
        }
    }

    private var pricingSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text(SystemMessages.deepSeekPricingSection)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.ink)
                Spacer(minLength: Spacing.sm)
                Text(SystemMessages.deepSeekPricingUnit)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
            }
            .accessibilityIdentifier("system.deepseek.pricing")
            pricingTable
        }
    }

    private var pricingTable: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.md) {
                Color.clear.frame(maxWidth: .infinity, alignment: .leading)
                Text(SystemMessages.deepSeekIdlePrice)
                    .font(Typography.rowDetail.weight(.medium))
                    .foregroundStyle(.inkSoft)
                    .frame(width: SettingLayout.narrowWidth, alignment: .leading)
                Text(SystemMessages.deepSeekPeakPrice)
                    .font(Typography.rowDetail.weight(.medium))
                    .foregroundStyle(.inkSoft)
                    .frame(width: SettingLayout.narrowWidth, alignment: .leading)
            }
            priceRow(
                SystemMessages.deepSeekPriceHit, idle: "deepseek.price_hit_idle", peak: "deepseek.price_hit_peak")
            priceRow(
                SystemMessages.deepSeekPriceMiss, idle: "deepseek.price_miss_idle", peak: "deepseek.price_miss_peak")
            priceRow(
                SystemMessages.deepSeekPriceOut, idle: "deepseek.price_out_idle", peak: "deepseek.price_out_peak")
        }
    }

    @ViewBuilder
    private func priceRow(_ title: String, idle: String, peak: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            Text(title)
                .font(Typography.rowDetail)
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            priceCell(key: idle, label: SystemMessages.deepSeekIdlePrice)
            priceCell(key: peak, label: SystemMessages.deepSeekPeakPrice)
        }
    }

    @ViewBuilder
    private func priceCell(key: String, label: String) -> some View {
        if let field = group.field(for: key) {
            SettingFieldView(
                group: group, field: field, labelOverride: label, mono: true, keyboard: .decimalPad
            )
            .frame(width: SettingLayout.narrowWidth)
        }
    }

    private var peakSection: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            HStack(alignment: .firstTextBaseline) {
                Text(SystemMessages.deepSeekPeakSection)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.ink)
                Spacer(minLength: Spacing.sm)
                Text(SystemMessages.deepSeekBeijingTime)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
            }
            .accessibilityIdentifier("system.deepseek.peak")
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Spacing.xl) {
                    peakDaysBlock
                    peakHoursBlock
                }
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    peakDaysBlock
                    peakHoursBlock
                }
            }
            if let field = group.field(for: "deepseek.holiday_url") {
                SettingFieldView(
                    group: group, field: field, labelOverride: SystemMessages.deepSeekHolidayURL, mono: true
                )
            }
        }
    }

    private var peakDaysBlock: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(SystemMessages.deepSeekPeakDays)
                .font(Typography.rowDetail.weight(.medium))
                .foregroundStyle(.ink)
            HStack(spacing: Spacing.sm) {
                ForEach(Array(PeakDays.labels.enumerated()), id: \.offset) { index, label in
                    let day = index + 1
                    let selected = peakDaysSelection.contains(day)
                    Button {
                        togglePeakDay(day)
                    } label: {
                        Text(label)
                            .font(Typography.rowDetail.weight(.medium))
                            .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                    }
                    .buttonStyle(selected ? .borderedProminent : .plain)
                    .tint(Token.accent)
                    .buttonBorderShape(.capsule)
                    .overlay {
                        if !selected {
                            Capsule().strokeBorder(Color.line, lineWidth: 1)
                        }
                    }
                    .disabled(group.formDisabled)
                    .accessibilityIdentifier("system.deepseek.peakDay.\(day)")
                }
            }
            if !group.error(for: "deepseek.peak_days").isEmpty {
                Text(group.error(for: "deepseek.peak_days"))
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("system.field.deepseek.peak_days.error")
            }
        }
    }

    @ViewBuilder
    private var peakHoursBlock: some View {
        if let field = group.field(for: "deepseek.peak_hours") {
            SettingFieldView(group: group, field: field, labelOverride: SystemMessages.deepSeekPeakHours)
                .frame(minWidth: SettingLayout.mediumMinWidth)
        }
    }

    private func togglePeakDay(_ day: Int) {
        var next = peakDaysSelection
        if next.contains(day) {
            next.remove(day)
        } else {
            next.insert(day)
        }
        group.setDraft("deepseek.peak_days", value: PeakDays.format(next))
    }
}