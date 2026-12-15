import OneBoxDesign
import SwiftUI

/// DeepSeekFormView 是 DeepSeek 组的专门版式，对齐 Web `DeepSeekForm.vue`。
struct DeepSeekFormView: View {
    @Bindable var group: SettingGroupModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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

    // 手机上一列排：密钥占满一行，模型名短，只给中档宽度（与通用表单按字段长短分档一致）。
    private var apiKeyAndModel: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            keyField
            modelField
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
                .frame(maxWidth: SettingLayout.mediumMinWidth, alignment: .leading)
        }
    }

    private var pricingSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            sectionHeader(
                SystemMessages.deepSeekPricingSection, note: SystemMessages.deepSeekPricingUnit,
                identifier: "system.deepseek.pricing")
            pricingTable
        }
    }

    /// sectionHeader 是一节的小标题，右边带一句注；并排放不下（辅助功能字号）就把注放到标题下面，免得两头都被挤成一字一行。
    private func sectionHeader(_ title: String, note: String, identifier: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                headerTitle(title)
                Spacer(minLength: Spacing.sm)
                headerNote(note)
            }
            .accessibilityIdentifier(identifier)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                headerTitle(title)
                headerNote(note)
            }
            .accessibilityIdentifier(identifier)
        }
    }

    private func headerTitle(_ title: String) -> some View {
        Text(title)
            .font(Typography.cardTitle)
            .foregroundStyle(.ink)
    }

    private func headerNote(_ note: String) -> some View {
        Text(note)
            .font(Typography.rowDetail)
            .foregroundStyle(.inkSoft)
    }

    /// 辅助功能字号下两列的格子放不下数字，改成每种价格一块、两个价格各占一行并写出名字。
    @ViewBuilder
    private var pricingTable: some View {
        if dynamicTypeSize.isAccessibilitySize {
            stackedPricing
        } else {
            gridPricing
        }
    }

    private var stackedPricing: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            stackedPriceRow(
                SystemMessages.deepSeekPriceHit, idle: "deepseek.price_hit_idle", peak: "deepseek.price_hit_peak")
            stackedPriceRow(
                SystemMessages.deepSeekPriceMiss, idle: "deepseek.price_miss_idle", peak: "deepseek.price_miss_peak")
            stackedPriceRow(
                SystemMessages.deepSeekPriceOut, idle: "deepseek.price_out_idle", peak: "deepseek.price_out_peak")
        }
    }

    private func stackedPriceRow(_ title: String, idle: String, peak: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title)
                .font(Typography.rowDetail.weight(.medium))
                .foregroundStyle(.ink)
            stackedPriceCell(key: idle, label: SystemMessages.deepSeekIdlePrice)
            stackedPriceCell(key: peak, label: SystemMessages.deepSeekPeakPrice)
        }
    }

    @ViewBuilder
    private func stackedPriceCell(key: String, label: String) -> some View {
        if let field = group.field(for: key) {
            SettingFieldView(group: group, field: field, labelOverride: label, mono: true, keyboard: .decimalPad)
                .frame(maxWidth: SettingLayout.mediumMinWidth, alignment: .leading)
        }
    }

    private var gridPricing: some View {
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
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
            priceCell(key: idle, label: SystemMessages.deepSeekIdlePrice)
            priceCell(key: peak, label: SystemMessages.deepSeekPeakPrice)
        }
    }

    /// priceCell 的标签就是表头，格子里不再写一遍；缺了的格子留空位，别的格子仍落在自己的列上。
    @ViewBuilder
    private func priceCell(key: String, label: String) -> some View {
        if let field = group.field(for: key) {
            SettingFieldView(
                group: group, field: field, labelOverride: label, mono: true, keyboard: .decimalPad, showsLabel: false
            )
            .frame(width: SettingLayout.narrowWidth)
        } else {
            Color.clear.frame(width: SettingLayout.narrowWidth, height: 0)
        }
    }

    private var peakSection: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            sectionHeader(
                SystemMessages.deepSeekPeakSection, note: SystemMessages.deepSeekBeijingTime,
                identifier: "system.deepseek.peak")
            peakDaysBlock
            peakHoursBlock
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
            // 七个排一行；辅助功能字号下放不下，就四个一行排成两行。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.sm) {
                    peakDayChips
                }
                LazyVGrid(columns: peakDayColumns, spacing: Spacing.sm) {
                    peakDayChips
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

    private var peakDayChips: some View {
        ForEach(1...PeakDays.labels.count, id: \.self) { day in
            peakDayChip(day)
        }
    }

    private var peakDayColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Spacing.sm), count: 4)
    }

    /// peakDayChip 七个等分一行：系统的按钮样式自带内边距，七个排开比手机的宽度还宽，所以自己画描边与淡底。
    /// 选中是强调色的淡底加描边，不选是细描边；白字不属于 Token，所以选中不用实心底。
    /// 最小宽度 36：七个加六条缝共 300 pt，手机竖屏放得下；字再大，`ViewThatFits` 就换成两行。
    private func peakDayChip(_ day: Int) -> some View {
        let selected = peakDaysSelection.contains(day)
        return Button {
            togglePeakDay(day)
        } label: {
            Text(PeakDays.labels[day - 1])
                .font(Typography.rowDetail.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Token.link : Token.ink)
                .frame(minWidth: 36, maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                .background(selected ? Token.accent.opacity(0.12) : Color.clear, in: .capsule)
                .overlay {
                    Capsule().strokeBorder(selected ? Token.accent : Token.line, lineWidth: selected ? 1.5 : 1)
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .disabled(group.formDisabled)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("system.deepseek.peakDay.\(day)")
    }

    @ViewBuilder
    private var peakHoursBlock: some View {
        if let field = group.field(for: "deepseek.peak_hours") {
            SettingFieldView(group: group, field: field, labelOverride: SystemMessages.deepSeekPeakHours)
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
