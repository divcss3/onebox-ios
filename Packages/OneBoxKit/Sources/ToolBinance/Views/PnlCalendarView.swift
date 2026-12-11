import OneBoxDesign
import SwiftUI

/// PnlCalendarView 是盈亏日历，对应 Web 的 `PnlCalendar.vue`：月视图周一到周日七列，有收入流水的一天写净盈亏，年视图是十二个月；
/// 数字不带正负号，涨红跌绿。点一个有数字的格子，上面写出那天的净盈亏与收益率（Web 是鼠标停在格子上的说明，手机上没有悬停）。
/// 日历下面是这一页（这个月或这一年）的合计。
struct PnlCalendarView: View {
    let history: BinanceHistory

    @State private var calendar: BinanceCalendarModel

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var detailHeight = 40.0

    init(history: BinanceHistory) {
        self.history = history
        _calendar = State(initialValue: BinanceCalendarModel(today: history.today))
    }

    private var mode: Binding<BinanceCalendarMode> {
        Binding(get: { calendar.mode }, set: { calendar.setMode($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if calendar.mode == .month { detail }
            grid
            summary
        }
        // 过了北京零点，云服务回的「今天」换了一天：日历跟着回到今天所在的月份，免得停在上个月。
        .onChange(of: history.today) { _, today in calendar.resync(today: today) }
    }

    /// grid 是月或年的格子。密集的格子不跟着系统字号无限放大：放大到第一档无障碍字号就放不下七列，
    /// 读屏软件读的是每格完整的一句话；格子的高度在被限制后的字号下取，别在限制之外放大成一块块空白。
    private var grid: some View {
        Group {
            switch calendar.mode {
            case .month: MonthGrid(history: history, calendar: calendar)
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
                modePicker
                stepper
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 8) {
                    modePicker
                    Spacer(minLength: 8)
                    stepper
                }
                VStack(alignment: .leading, spacing: 8) {
                    modePicker
                    stepper
                }
            }
        }
    }

    private var modePicker: some View {
        SegmentedChoice(
            label: BinanceStatsMessages.granularity, options: BinanceCalendarMode.allCases, selection: mode,
            title: { $0.title }, identifier: "binance.calendar.mode"
        )
        // 无障碍字号下它是个点开的菜单，菜单按钮要靠左，不能在一百六十点宽的框里居中。
        .frame(maxWidth: 160, alignment: .leading)
    }

    private var stepper: some View {
        HStack(spacing: 0) {
            stepButton(
                symbol: "chevron.left", label: BinanceStatsMessages.previousPeriod,
                enabled: calendar.canGoPrevious(first: history.first), identifier: "binance.calendar.previous"
            ) { calendar.previous(first: history.first) }
            Text(calendar.title)
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(.ink)
                // 标题不折行：折了行 `ViewThatFits` 就以为并排放得下，实际是把「2026」与「-12」拆成两行。
                .fixedSize()
                .frame(minWidth: 96)
                .accessibilityIdentifier("binance.calendar.title")
            stepButton(
                symbol: "chevron.right", label: BinanceStatsMessages.nextPeriod,
                enabled: calendar.canGoNext(today: history.today), identifier: "binance.calendar.next"
            ) { calendar.next(today: history.today) }
        }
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
        .foregroundStyle(enabled ? Token.accent : Token.inkMuted)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    // MARK: 明细

    /// detail 是点中一天之后的说明；没点就是一句提示。放在格子上面（点的时候一定看得见），并始终占着两行的位置，免得点一下格子就往下顶。
    private var detail: some View {
        Group {
            if let text = detailText {
                Text(verbatim: text)
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(.ink)
                    .accessibilityIdentifier("binance.calendar.detail")
            } else {
                Text(BinanceStatsMessages.calendarHint)
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("binance.calendar.hint")
            }
        }
        .frame(maxWidth: .infinity, minHeight: detailHeight, alignment: .topLeading)
    }

    /// detailText 按点中的那一天算说明；那一天不是有流水的格子（翻页或重读之后）就没有。
    private var detailText: String? {
        guard let date = calendar.selected else { return nil }
        let cell = MonthGrid.cells(history: history, calendar: calendar).first { $0.date == date && $0.kind == .pnl }
        guard let cell, let pnl = cell.pnl, let ratio = cell.ratio else { return nil }
        return BinanceStatsPresentation.dayDetail(label: date, pnl: pnl, ratio: ratio)
    }

    // MARK: 合计

    /// summary 是这一页的合计：金额与收益率取绝对值，盈亏用「盈利」「亏损」两个字说；没有交易记录就说一句没有。
    private var summary: some View {
        let period = BinanceCalendar.summary(
            history: history, mode: calendar.mode, year: calendar.year, month: calendar.month)
        return Text(Self.summaryText(BinanceStatsPresentation.summary(period, title: calendar.title)))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("binance.calendar.summary")
    }

    /// summaryText 把合计拼成一段带颜色的文字：整句是次要色，金额与收益率按盈亏上色并加重；要拼成同一个 `Text` 才能自然折行。
    private static func summaryText(_ summary: BinanceCalendarSummary) -> AttributedString {
        var text = AttributedString()
        switch summary {
        case .figures(let lead, let amount, let middle, let ratio, let tone):
            text.append(lead, color: Token.inkSoft)
            text.append(amount, color: tone.color, weight: .medium)
            text.append(middle, color: Token.inkSoft)
            text.append(ratio, color: tone.color, weight: .medium)
        case .noTrades(let sentence):
            text.append(sentence, color: Token.inkSoft)
        }
        return text
    }
}

extension AttributedString {
    /// append 接一段带颜色与字重的文字，字号固定为 `subheadline`，随系统字号缩放。
    fileprivate mutating func append(_ text: String, color: Color, weight: Font.Weight = .regular) {
        guard !text.isEmpty else { return }
        var run = AttributedString(text)
        run.foregroundColor = color
        run.font = .subheadline.weight(weight).monospacedDigit()
        append(run)
    }
}

/// MonthGrid 是月视图：周一到周日七列，首行用空位对齐。
private struct MonthGrid: View {
    let history: BinanceHistory
    let calendar: BinanceCalendarModel

    @ScaledMetric(relativeTo: .caption) private var cellHeight = 52.0

    /// cells 是这个月的格子；详情要按同样的口径找到被点中的那一格，所以与视图共用。
    static func cells(history: BinanceHistory, calendar: BinanceCalendarModel) -> [BinanceCalendarCell] {
        BinanceCalendar.monthCells(
            year: calendar.year, month: calendar.month, today: history.today, first: history.first,
            byDate: BinanceCalendar.dayMap(history.days))
    }

    private static let columns = 7

    var body: some View {
        let cells = Self.cells(history: history, calendar: calendar)
        let rows = stride(from: 0, to: cells.count, by: Self.columns).map {
            Array(cells[$0..<min($0 + Self.columns, cells.count)])
        }
        // 非惰性的 `Grid`：惰性容器只给屏幕上的格子生成无障碍元素，读屏软件与界面测试就看不到屏外的那几天。
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow {
                ForEach(BinanceStatsMessages.weekdays, id: \.self) { name in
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
                            cell: cell, isSelected: cell.kind == .pnl && calendar.selected == cell.date,
                            height: cellHeight
                        ) { calendar.select(cell.date) }
                    }
                    // 最后一行不满七格：补空位，列宽才与上面对齐。
                    ForEach(0..<(Self.columns - row.count), id: \.self) { _ in
                        Color.clear.frame(height: cellHeight).accessibilityHidden(true)
                    }
                }
            }
        }
    }
}

/// MonthCellView 是月历里的一格：有流水的是按钮（点一下看明细），其余只是格子。
private struct MonthCellView: View {
    let cell: BinanceCalendarCell
    let isSelected: Bool
    let height: Double
    let action: () -> Void

    var body: some View {
        switch cell.kind {
        case .pad:
            Color.clear
                .frame(height: height)
                .accessibilityHidden(true)
        case .blank:
            face
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(BinanceStatsPresentation.cellLabel(cell))
                .accessibilityIdentifier("binance.calendar.cell.\(cell.date)")
        case .pnl:
            Button(action: action) { face }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(BinanceStatsPresentation.cellLabel(cell))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("binance.calendar.cell.\(cell.date)")
        }
    }

    /// face 是格子的样子：日期数字，有流水的再写净盈亏。
    private var face: some View {
        VStack(spacing: 2) {
            Text(verbatim: "\(cell.day)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.inkSoft)
            if let pnl = cell.pnl {
                Text(verbatim: BinanceFormat.abbreviatedCalendarPnl(pnl))
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(BinanceFormat.calendarTone(pnl).color)
                    // 数字长的（123.4）缩小一点，放不下也不折行。
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity, minHeight: height)
        .padding(.horizontal, 2)
        .background(cell.isToday ? Token.accent.opacity(0.06) : Color.clear, in: .rect(cornerRadius: Radius.control))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(border, lineWidth: isSelected ? 2 : 1)
        }
        .contentShape(Rectangle())
    }

    /// border 是格子的边：选中是强调色，今天是淡一些的强调色，其余是一层发丝线。
    private var border: Color {
        if isSelected { return Token.accent }
        return cell.isToday ? Token.accent.opacity(0.4) : Token.shade.opacity(0.06)
    }
}

/// YearGrid 是年视图：十二个月三列四行，每格是这个月的净盈亏，没有流水的月份只写月份。
private struct YearGrid: View {
    let history: BinanceHistory
    let calendar: BinanceCalendarModel

    @ScaledMetric(relativeTo: .caption) private var cellHeight = 52.0

    var body: some View {
        let months = BinanceCalendar.yearMonths(year: calendar.year, months: history.months)
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(0..<4, id: \.self) { row in
                GridRow {
                    ForEach(months[(row * 3)..<(row * 3 + 3)], id: \.month) { cell in
                        YearCellView(cell: cell, height: cellHeight)
                    }
                }
            }
        }
    }
}

private struct YearCellView: View {
    let cell: BinanceYearMonth
    let height: Double

    var body: some View {
        VStack(spacing: 2) {
            Text(BinanceStatsMessages.monthName(cell.month))
                .font(.caption)
                .foregroundStyle(.inkSoft)
            if let pnl = cell.pnl {
                Text(verbatim: BinanceFormat.calendarPnl(pnl))
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(BinanceFormat.calendarTone(pnl).color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity, minHeight: height)
        .padding(.horizontal, 2)
        .overlay {
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(Token.shade.opacity(0.06), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BinanceStatsPresentation.monthLabel(cell))
        .accessibilityIdentifier("binance.calendar.month.\(cell.month)")
    }
}
