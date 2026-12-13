import OneBoxDesign
import SwiftUI

/// ProfitCalendarView 是单日盈亏日历，对应 Web 的 `ProfitCalendar.vue`：月视图排周一到周五（周末没有净值），年视图是十二个月的合计；
/// 涨红跌绿，休息日写「休」，净值还没公布的写「—」。点一格，上面写出那天（那个月）的明细：
/// 格子里的数字只有一位小数，明细给精确值，并带上累计收益与市值。
struct ProfitCalendarView: View {
    let history: FundHistory
    let calendar: ProfitCalendarModel

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var detailHeight = 44.0

    private var mode: Binding<CalendarMode> {
        Binding(get: { calendar.mode }, set: { calendar.setMode($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            header
            detail
            grid
        }
    }

    /// grid 是月或年的格子。密集的格子不跟着系统字号无限放大：放大到第一档无障碍字号就会放不下五列，
    /// 读屏软件读的是每格完整的一句话；格子的高度在被限制后的字号下取，别在限制之外放大成一块块空白。
    private var grid: some View {
        Group {
            switch calendar.mode {
            case .month: MonthGrid(history: history, calendar: calendar, today: history.today)
            case .year: YearGrid(history: history, calendar: calendar)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    // MARK: 翻页

    /// header 是粒度与翻页器：放不下并排就上下排。无障碍字号一律上下排：`ViewThatFits` 量的是各部分的理想宽度，
    /// 而分段控件实际会撑到它的上限，量出来放得下的并排，摆出来翻页器的标题会压到箭头上。
    @ViewBuilder private var header: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                stepper
                modePicker
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 8) {
                    stepper
                    Spacer(minLength: 8)
                    modePicker
                }
                VStack(alignment: .leading, spacing: 8) {
                    stepper
                    modePicker
                }
            }
        }
    }

    private var modePicker: some View {
        SegmentedChoice(
            label: FundReturnMessages.calendarGranularity, options: CalendarMode.allCases, selection: mode,
            title: { $0.title }, identifier: "fund.calendar.mode"
        )
        .frame(maxWidth: 160)
    }

    private var stepper: some View {
        HStack(spacing: 0) {
            stepButton(
                symbol: "chevron.left", label: FundReturnMessages.previousPeriod,
                enabled: calendar.canGoPrevious(firstDate: history.firstDate), identifier: "fund.calendar.previous"
            ) { calendar.previous(firstDate: history.firstDate) }
            Text(stepperTitle)
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(.ink)
                // 标题不折行：折了行 `ViewThatFits` 就以为并排放得下，实际是把「2026」与「-12」拆成两行。
                .fixedSize()
                .frame(minWidth: 96)
                .accessibilityIdentifier("fund.calendar.title")
            stepButton(
                symbol: "chevron.right", label: FundReturnMessages.nextPeriod,
                enabled: calendar.canGoNext(today: history.today), identifier: "fund.calendar.next"
            ) { calendar.next(today: history.today) }
        }
    }

    private var stepperTitle: String {
        calendar.mode == .month
            ? FundReturnMessages.monthStepperTitle(year: calendar.year, month: calendar.month) : calendar.title
    }

    private func stepButton(
        symbol: String, label: String, enabled: Bool, identifier: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(enabled ? Token.ink : Token.inkMuted)
        .background(enabled ? Token.shade.opacity(0.06) : Color.clear, in: .circle)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    // MARK: 明细

    /// detail 是点中一格之后的说明；没点就是一句提示。放在格子上面（点的时候一定看得见），并始终占着两行的位置，免得点一下格子就往下顶。
    private var detail: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let info = detailText {
                Text(verbatim: info.title)
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(.ink)
                    .accessibilityIdentifier("fund.calendar.detail.title")
                if let second = info.detail {
                    Text(verbatim: second)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("fund.calendar.detail.more")
                }
            } else {
                Text(FundReturnMessages.calendarHint)
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("fund.calendar.detail.hint")
            }
        }
        .frame(maxWidth: .infinity, minHeight: detailHeight, alignment: .topLeading)
    }

    /// detailText 按点中的格子算说明：月视图的键是日期，年视图的键是「年-月」。
    private var detailText: (title: String, detail: String?)? {
        guard let key = calendar.selected else { return nil }
        switch calendar.mode {
        case .month:
            let cells = MonthGrid.cells(history: history, calendar: calendar)
            guard let cell = cells.first(where: { $0.date == key }) else { return nil }
            let point = history.points.last { $0.date == key }
            return FundReturnPresentation.cellDetail(cell, point: point)
        case .year:
            let months = FundCalendar.yearMonths(year: calendar.year, points: history.points)
            guard
                let cell = months.first(where: {
                    FundReturnMessages.monthTitle(year: calendar.year, month: $0.month) == key
                })
            else { return nil }
            return (FundReturnPresentation.monthDetail(year: calendar.year, cell: cell), nil)
        }
    }
}

/// MonthGrid 是月视图：周一到周五五列，首行用空位对齐。
private struct MonthGrid: View {
    let history: FundHistory
    let calendar: ProfitCalendarModel
    let today: String

    @ScaledMetric(relativeTo: .caption) private var cellHeight = 52.0

    /// cells 是这个月的格子；详情要按同样的口径找到被点中的那一格，所以与视图共用。
    static func cells(history: FundHistory, calendar: ProfitCalendarModel) -> [CalendarCell] {
        FundCalendar.monthCells(
            year: calendar.year, month: calendar.month, today: history.today, firstDate: history.firstDate,
            latestDate: history.latestDate, dailyByDate: FundCalendar.dailyByDate(history.points),
            restDays: Set(history.restDays))
    }

    private static let columns = 5

    var body: some View {
        let cells = Self.cells(history: history, calendar: calendar)
        let rows = stride(from: 0, to: cells.count, by: Self.columns).map {
            Array(cells[$0..<min($0 + Self.columns, cells.count)])
        }
        // 非惰性的 `Grid`：惰性容器只给屏幕上的格子生成无障碍元素，读屏软件与界面测试就看不到屏外的那几天。
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow {
                ForEach(FundReturnMessages.weekdays, id: \.self) { name in
                    Text(name)
                        .font(.caption)
                        .foregroundStyle(.inkSoft)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(row) { cell in
                        MonthCellView(
                            cell: cell, today: today,
                            isSelected: cell.kind != .pad && calendar.selected == cell.date,
                            height: cellHeight
                        ) { calendar.select(cell.date) }
                    }
                    // 最后一行不满五格：补空位，列宽才与上面对齐。
                    ForEach(0..<(Self.columns - row.count), id: \.self) { _ in
                        Color.clear.frame(height: cellHeight).accessibilityHidden(true)
                    }
                }
            }
        }
    }
}

private struct MonthCellView: View {
    let cell: CalendarCell
    let today: String
    let isSelected: Bool
    let height: Double
    let action: () -> Void

    var body: some View {
        if cell.kind == .pad {
            Color.clear
                .frame(height: height)
                .accessibilityHidden(true)
        } else {
            let future = isFutureDay
            Button(action: action) {
                VStack(spacing: 2) {
                    Text(verbatim: "\(cell.day)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.inkSoft)
                    content
                }
                .frame(maxWidth: .infinity, minHeight: height)
                .padding(.horizontal, 2)
                .background(cellBackground, in: .rect(cornerRadius: Radius.control))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .strokeBorder(border, lineWidth: isSelected ? 2 : 1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(future)
            .opacity(future ? 0.4 : 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(FundReturnPresentation.cellLabel(cell))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("fund.calendar.cell.\(cell.date)")
        }
    }

    @ViewBuilder private var content: some View {
        switch cell.kind {
        case .rest:
            Text(FundReturnMessages.restMark)
                .font(.caption)
                .foregroundStyle(.inkMuted)
        case .dash:
            Text(FundReturnMessages.pendingMark)
                .font(.caption)
                .foregroundStyle(.inkMuted)
        case .pl:
            if let daily = cell.daily {
                Text(verbatim: FundFormat.abbreviatedCalendarPl(daily))
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(FundFormat.calendarTone(daily).style)
                    // 数字长的（+1,222.2）缩小一点，放不下也不折行。
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        case .pad, .blank:
            EmptyView()
        }
    }

    private var isFutureDay: Bool {
        !cell.date.isEmpty && FundDates.isBefore(today, cell.date)
    }

    private var cellBackground: Color {
        if isSelected { return Token.link.opacity(0.12) }
        if cell.isToday { return Token.accent.opacity(0.06) }
        return Color.clear
    }

    /// border 是格子的边：选中是强调色，今天是淡一些的强调色，其余是一层发丝线。
    private var border: Color {
        if isSelected { return Token.link }
        return cell.isToday ? Token.accent.opacity(0.4) : Token.shade.opacity(0.06)
    }
}

/// YearGrid 是年视图：十二个月三列四行，每格是这个月当日收益的合计，没有记录的月份只写月份。
private struct YearGrid: View {
    let history: FundHistory
    let calendar: ProfitCalendarModel

    @ScaledMetric(relativeTo: .caption) private var cellHeight = 52.0

    var body: some View {
        let months = FundCalendar.yearMonths(year: calendar.year, points: history.points)
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(0..<4, id: \.self) { row in
                GridRow {
                    ForEach(months[(row * 3)..<(row * 3 + 3)], id: \.month) { cell in
                        YearCellView(
                            year: calendar.year, cell: cell,
                            isSelected: calendar.selected
                                == FundReturnMessages.monthTitle(year: calendar.year, month: cell.month),
                            height: cellHeight
                        ) { calendar.select(FundReturnMessages.monthTitle(year: calendar.year, month: cell.month)) }
                    }
                }
            }
        }
    }
}

private struct YearCellView: View {
    let year: Int
    let cell: YearMonthCell
    let isSelected: Bool
    let height: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(FundReturnMessages.monthName(cell.month))
                    .font(.caption)
                    .foregroundStyle(.inkSoft)
                if let total = cell.total {
                    Text(verbatim: FundFormat.calendarPl(total))
                        .font(.subheadline.weight(.medium).monospacedDigit())
                        .foregroundStyle(FundFormat.calendarTone(total).style)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, 2)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(isSelected ? Token.accent : Token.shade.opacity(0.06), lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FundReturnPresentation.monthDetail(year: year, cell: cell))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("fund.calendar.month.\(cell.month)")
    }
}
