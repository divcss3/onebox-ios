import OneBoxCore
import OneBoxDesign
import SwiftUI

extension EtfTone {
    /// style 是这个语气的文字色：红涨绿跌；缺数据用次要色，溢价与费率用正文色。
    var style: Color {
        switch self {
        case .rise: Token.rise
        case .fall: Token.fall
        case .ink: Token.ink
        case .soft: Token.inkSoft
        }
    }
}

/// NasdaqEtfView 是「纳指 ETF」一块：固定 12 只场内纳指 ETF 的对比。读到数据之后是两组：上面一组是「更新时间与刷新」「三个奖项」，
/// 下面一组是可排序的 12 只基金，一只一行；没读到、读失败、名单为空时是一个带说明的容器（读取的各种状态都在容器里，与 Web 一致）。
/// 个别基金缺的数只在对应的格子里写破折号，不影响其他基金。
struct NasdaqEtfView: View {
    let model: EtfViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if let snapshot = model.state.value, !snapshot.items.isEmpty {
                EtfContentView(model: model, snapshot: snapshot)
            } else {
                // 没有数据可摆：加载中的骨架、失败的提示与「名单为空」都由 `LoadStateView` 画，内容那一支用不到。
                GroupedSection(FundEtfMessages.title) {
                    LoadStateView(
                        model.state, failureTitle: FundEtfMessages.loadFailureTitle, emptyText: FundEtfMessages.empty,
                        isEmpty: { $0.items.isEmpty }, refreshFailed: model.refreshFailed,
                        retry: { Task { await model.refresh() } }
                    ) { _ in
                        EmptyView()
                    }
                    .padding(Spacing.lg)
                }
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fund.etf")
    }
}

/// EtfStatusRow 是第一组顶上的一行：起算年份、净值日与行情时间，右边是「刷新」。
/// 刷新是 44 pt 的图标按钮，读的时候换成转圈并禁用；时间写在左边整行宽里，不与按钮抢位置。
private struct EtfStatusRow: View {
    let model: EtfViewModel
    let snapshot: EtfSnapshot

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            EtfMetaLine(parts: FundEtfPresentation.metaParts(snapshot))
            Spacer(minLength: 0)
            Button {
                Task { await model.refresh() }
            } label: {
                Group {
                    if model.isRefreshing {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .foregroundStyle(.link)
                    }
                }
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(model.isRefreshing)
            .accessibilityLabel(FundEtfMessages.refreshLabel)
            .accessibilityIdentifier("fund.etf.refresh")
        }
        .padding(.leading, Spacing.lg)
        .padding(.trailing, Spacing.xs)
        .frame(minHeight: Metrics.minTapTarget)
    }
}

/// EtfMetaLine 是更新时间一行：一行放得下就写成「2025 年末起 · 净值 12-07 · 行情 12-08 15:00」；
/// 放不下（大字号、窄屏）就一段一行，不让「·」落在行首、日期与时间被拆开。
private struct EtfMetaLine: View {
    let parts: [String]

    private var joined: String { parts.joined(separator: " · ") }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(verbatim: joined)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(parts, id: \.self) { Text(verbatim: $0) }
            }
        }
        .font(.footnote.monospacedDigit())
        .foregroundStyle(.inkMuted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(joined)
        .accessibilityIdentifier("fund.etf.meta")
    }
}

/// EtfContentView 是读到数据之后的内容：第一组（更新时间、读取与告警的提示、三个得奖行）、排序、第二组（基金一只一行）。
private struct EtfContentView: View {
    let model: EtfViewModel
    let snapshot: EtfSnapshot

    private var sort: Binding<EtfSortKey> {
        Binding(get: { model.sort }, set: { model.sort = $0 })
    }

    var body: some View {
        GroupedSection(FundEtfMessages.title) {
            EtfStatusRow(model: model, snapshot: snapshot)
            if model.refreshFailed {
                note(LoadMessages.staleNote, identifier: "loadState.stale")
            } else if FundEtfPresentation.hasWarnings(snapshot) {
                // 刷新失败而留着旧数据时只说「暂时刷新不了」；两句不同时说。
                note(FundEtfMessages.partialNotice, identifier: "fund.etf.notice")
            }
            ForEach(FundEtfPresentation.winners(snapshot)) { winner in
                EtfWinnerRow(winner: winner)
            }
        }
        SegmentedChoice(
            label: FundEtfMessages.sortLabel, options: EtfSortKey.allCases, selection: sort,
            title: { $0.title }, identifier: "fund.etf.sort")
        // 不用懒加载：不在屏幕上的行会从无障碍树里消失，读屏软件与界面测试都找不到它们；一共只有 12 行。
        GroupedSection {
            ForEach(FundEtfPresentation.rows(snapshot, sort: model.sort)) { row in
                EtfRowView(row: row)
            }
        }
        .animated(value: model.sort)
        .haptic(.selection, trigger: model.sort)
    }

    private func note(_ text: String, identifier: String) -> some View {
        Text(text)
            .font(Typography.rowDetail)
            .foregroundStyle(.warning)
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(identifier)
    }
}

/// EtfWinnerRow 是一个奖项的得主行：左边奖项名与得主，右边那项指标。放不下并排就上下排。
private struct EtfWinnerRow: View {
    let winner: EtfWinner

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                titles
                Spacer(minLength: Spacing.sm)
                figure
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                titles
                figure
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FundEtfPresentation.winnerSummary(winner))
        .accessibilityIdentifier("fund.etf.winner.\(winner.award.rawValue)")
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(winner.label)
                .font(.footnote)
                .foregroundStyle(.inkSoft)
            Text(verbatim: winner.names)
                .font(.subheadline)
                .foregroundStyle(.ink)
        }
    }

    private var figure: some View {
        Text(verbatim: winner.value)
            .font(.title3.weight(.semibold).monospacedDigit())
            .foregroundStyle(winner.tone.style)
    }
}

/// EtfRowView 是一只基金的一行：名次圆标、简称、代码与徽标、含金量，下面是增长、溢价、费率，最下面是净值一行。
private struct EtfRowView: View {
    let row: EtfRow

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            head
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Spacing.sm) { stats }
                VStack(alignment: .leading, spacing: Spacing.sm) { stats }
            }
            Text(verbatim: row.navLine)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.inkMuted)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 一行读成一句话：名次、名字、四个数与净值一行，分散成十几个元素要滑很多下。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FundEtfPresentation.rowSummary(row))
        .accessibilityIdentifier("fund.etf.row.\(row.item.code)")
    }

    /// head 是这一行的头一行：名次圆标、名字与徽标、含金量。放不下并排就上下排。
    private var head: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Spacing.md) {
                EtfRankBadge(text: row.rankText, isFirst: row.item.rank == 1)
                names
                Spacer(minLength: Spacing.sm)
                real
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .top, spacing: Spacing.md) {
                    EtfRankBadge(text: row.rankText, isFirst: row.item.rank == 1)
                    names
                }
                real
            }
        }
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verbatim: row.shortName)
                .font(.body.weight(.medium))
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            WrapLayout(spacing: Spacing.sm, lineSpacing: Spacing.xs) {
                Text(verbatim: row.item.symbol)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.inkSoft)
                ForEach(row.tags, id: \.self) { tag in
                    Chip(tag)
                }
            }
        }
    }

    private var real: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(verbatim: row.real)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(row.realTone.style)
            Text(FundEtfMessages.sortReal)
                .font(.caption)
                .foregroundStyle(.inkMuted)
        }
    }

    @ViewBuilder private var stats: some View {
        stat(FundEtfMessages.sortGrowth, row.growth, tone: row.growthTone)
        stat(FundEtfMessages.sortPremium, row.premium, tone: .ink)
        stat(FundEtfMessages.sortFee, row.fee, tone: .ink)
    }

    private func stat(_ title: String, _ value: String, tone: EtfTone) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.inkSoft)
            Text(verbatim: value)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(tone.style)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// EtfRankBadge 是名次圆标：第一名实心，其余淡底。缺名次写破折号。
private struct EtfRankBadge: View {
    let text: String
    let isFirst: Bool

    /// 跟着字号长大：大字号下数字撑得比固定的圆标大，会溢出。
    @ScaledMetric(relativeTo: .caption) private var size = 24.0

    var body: some View {
        Text(verbatim: text)
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(isFirst ? Token.canvas : Token.inkSoft)
            .frame(width: size, height: size)
            .background(isFirst ? Token.ink : Token.shade.opacity(0.06), in: .circle)
    }
}

/// WrapLayout 让子视图一行排不下就换行，对应 CSS 的 `flex flex-wrap`：代码与几个徽标在窄卡片里要折行，不能被截断。
private struct WrapLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                y += rowHeight + lineSpacing
                x = 0
                rowHeight = 0
            }
            x += size.width
            widest = max(widest, x)
            x += spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += rowHeight + lineSpacing
                x = bounds.minX
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
