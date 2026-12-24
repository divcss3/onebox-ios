import OneBoxCore
import OneBoxDesign
import SwiftUI

/// PairListView 是币安页顶部的交易对卡片：一张卡里纵向列出交易对，默认只露前四个，
/// 其余点底部「展开其余 N 个标的」展开；长按一行可直接上下拖动排序，松手后保存。
struct PairListView: View {
    let pairs: [BinancePair]
    let sparkCloses: [String: [Double]]
    let sparkSession: [String: BinanceSpark.SessionBase]
    let serverTime: Int64
    let orderError: String
    @Binding var dragging: Bool
    let onEdit: (BinancePair) -> Void
    let onOrder: (BinancePair) -> Void
    let onReorder: ([String]) -> Void
    let onClearOrderError: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @State private var expanded = false
    @State private var drag: DragState?
    @State private var liftHaptic = 0
    /// suppressTap 在长按开始后压住松手时可能落到行上的那次点按，免得拖完/长按后顺手打开编辑或下单弹层。
    @State private var suppressTap = false

    static let collapsedCount = BinancePairList.collapsedCount
    /// rowHeight 是每行的固定高度（含行间分隔线），拖动时按它换算手指跨过了几行。
    static let rowHeight: CGFloat = 84

    private struct DragState: Equatable {
        let symbol: String
        let origin: Int
        let snapshot: [BinancePair]
        var target: Int
        var translation: CGFloat
    }

    private var displayedPairs: [BinancePair] {
        if let drag {
            return BinancePairOrder.reordered(drag.snapshot, from: drag.origin, to: drag.target)
        }
        return BinancePairList.visible(pairs, expanded: expanded)
    }

    private var remainingCount: Int {
        BinancePairList.remaining(pairs)
    }

    var body: some View {
        OneBoxCard(padded: false) {
            VStack(spacing: 0) {
                ForEach(Array(displayedPairs.enumerated()), id: \.element.symbol) { index, pair in
                    row(pair, index: index)
                }
                if remainingCount > 0 {
                    divider
                    expandButton
                }
                if !orderError.isEmpty {
                    divider
                    Text(orderError)
                        .font(Typography.caption)
                        .foregroundStyle(.danger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Spacing.lg)
                        .padding(.vertical, Spacing.md)
                        .accessibilityIdentifier("binance.pair.sort.error")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.pairs.card")
        .haptic(.medium, trigger: liftHaptic)
        .onDisappear { cancelDrag() }
    }

    private var divider: some View {
        Rectangle()
            .fill(Token.line)
            .frame(height: 1 / displayScale)
            .padding(.horizontal, Spacing.lg)
            .accessibilityHidden(true)
    }

    private var expandButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : Motion.snappy) {
                expanded.toggle()
            }
        } label: {
            HStack(spacing: Spacing.xs) {
                Text(expanded ? BinanceMessages.collapsePairs : BinanceMessages.expandRemainingPairs(remainingCount))
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    .accessibilityHidden(true)
            }
            .font(Typography.rowDetail.weight(.semibold))
            .foregroundStyle(Token.accent)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("binance.pairs.toggle")
    }

    private func row(_ pair: BinancePair, index: Int) -> some View {
        let isDragging = drag?.symbol == pair.symbol
        let animation: Animation? = reduceMotion || isDragging ? nil : Motion.snappy
        return GeometryReader { proxy in
            PairCardView(
                pair: pair,
                sparkCloses: sparkCloses[pair.symbol] ?? [],
                sparkSession: sparkSession[pair.symbol],
                serverTime: serverTime,
                onEdit: { handleTap(pair, order: false) },
                onOrder: { handleTap(pair, order: true) }
            )
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .simultaneousGesture(longPressDragGesture(for: pair))
        }
        .padding(.horizontal, Spacing.lg)
        .frame(height: Self.rowHeight)
        .background {
            if isDragging {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(Token.surface)
                    .elevation(Shadow.cardHover)
            }
        }
        .overlay(alignment: .top) {
            if index > 0 {
                divider
            }
        }
        .scaleEffect(isDragging ? 1.02 : 1)
        .offset(y: dragOffset(for: pair, index: index))
        .zIndex(isDragging ? 1 : 0)
        .animation(animation, value: index)
        .accessibilityAction(named: Text(BinanceMessages.movePairUpA11y(pair.symbol))) { nudge(pair, by: -1) }
        .accessibilityAction(named: Text(BinanceMessages.movePairDownA11y(pair.symbol))) { nudge(pair, by: 1) }
    }

    private func dragOffset(for pair: BinancePair, index: Int) -> CGFloat {
        guard let drag, drag.symbol == pair.symbol else { return 0 }
        return CGFloat(drag.origin) * Self.rowHeight + drag.translation - CGFloat(index) * Self.rowHeight
    }

    private func longPressDragGesture(for pair: BinancePair) -> some Gesture {
        LongPressGesture(minimumDuration: 0.5)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .onChanged { value in
                guard case .second(true, let dragValue) = value else { return }
                if drag == nil { beginDrag(pair) }
                if let dragValue { updateDrag(translation: dragValue.translation.height) }
            }
            .onEnded { value in
                if case .second(true, _) = value {
                    finishDrag()
                } else {
                    cancelDrag()
                }
            }
    }

    private func handleTap(_ pair: BinancePair, order: Bool) {
        if suppressTap {
            suppressTap = false
            return
        }
        if order {
            onOrder(pair)
        } else {
            onEdit(pair)
        }
    }

    private func beginDrag(_ pair: BinancePair) {
        guard drag == nil, pairs.count > 1 else { return }
        onClearOrderError()
        suppressTap = true
        // 折叠时长按排序自动展开全部，才能把可见的行拖到藏起来的行后面。
        expanded = true
        let snapshot = pairs
        guard let origin = snapshot.firstIndex(where: { $0.symbol == pair.symbol }) else { return }
        drag = DragState(symbol: pair.symbol, origin: origin, snapshot: snapshot, target: origin, translation: 0)
        dragging = true
        liftHaptic += 1
    }

    private func updateDrag(translation: CGFloat) {
        guard var state = drag else { return }
        state.translation = translation
        let steps = Int((translation / Self.rowHeight).rounded())
        state.target = max(0, min(state.snapshot.count - 1, state.origin + steps))
        drag = state
    }

    private func finishDrag() {
        guard let state = drag else { return }
        drag = nil
        dragging = false
        clearTapSuppressionSoon()
        guard state.target != state.origin else { return }
        let ordered = BinancePairOrder.reordered(state.snapshot, from: state.origin, to: state.target)
        onReorder(ordered.map(\.symbol))
    }

    private func cancelDrag() {
        guard drag != nil else { return }
        drag = nil
        dragging = false
        clearTapSuppressionSoon()
    }

    private func clearTapSuppressionSoon() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            suppressTap = false
        }
    }

    private func nudge(_ pair: BinancePair, by delta: Int) {
        let list = displayedPairs
        guard let index = list.firstIndex(where: { $0.symbol == pair.symbol }) else { return }
        let target = index + delta
        guard target >= 0, target < list.count else { return }
        onClearOrderError()
        let fullIndex = pairs.firstIndex(where: { $0.symbol == pair.symbol }) ?? index
        let fullTarget = pairs.firstIndex(where: { $0.symbol == list[target].symbol }) ?? target
        let ordered = BinancePairOrder.reordered(pairs, from: fullIndex, to: fullTarget)
        onReorder(ordered.map(\.symbol))
    }
}
