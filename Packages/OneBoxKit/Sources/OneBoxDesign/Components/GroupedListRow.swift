import SwiftUI

/// GroupedListPosition 是 `List` 里的一行在它那一组中的位置：决定哪几个角是圆的、底边有没有发丝线。
public enum GroupedListPosition: Sendable, Equatable {
    case only
    case first
    case middle
    case last

    public init(isFirst: Bool, isLast: Bool) {
        switch (isFirst, isLast) {
        case (true, true): self = .only
        case (true, false): self = .first
        case (false, true): self = .last
        case (false, false): self = .middle
        }
    }

    /// init(index:count:hasTrailingRow:) 按数据行的序号与个数算位置；数据行后面还跟着同一张卡片里的别的行
    /// （如「加载更多」）时，最后一个数据行就不是这一组的尾。
    public init(index: Int, count: Int, hasTrailingRow: Bool = false) {
        self.init(isFirst: index == 0, isLast: index == count - 1 && !hasTrailingRow)
    }

    var topRadius: CGFloat { self == .only || self == .first ? Radius.card : 0 }
    var bottomRadius: CGFloat { self == .only || self == .last ? Radius.card : 0 }
    var hasSeparator: Bool { self == .first || self == .middle }

    var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            cornerRadii: RectangleCornerRadii(
                topLeading: topRadius, bottomLeading: bottomRadius, bottomTrailing: bottomRadius, topTrailing: topRadius
            ),
            style: .continuous)
    }
}

extension View {
    /// cardListStyle 把 `List` 摆成「`canvas` 底上的一列卡片」：普通样式、透明的滚动底、左右各留 `Spacing.lg`，
    /// 行高不被系统撑大（提示、空状态这类单行的块才不会被拉高）。卡片由行自己画（`groupedListRow`、`listBlock`）。
    public func cardListStyle() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .contentMargins(.top, Spacing.sm, for: .scrollContent)
            .contentMargins(.bottom, Spacing.xl, for: .scrollContent)
            .padding(.horizontal, Spacing.lg)
            .background(.canvas)
    }

    /// listBlock 让 `List` 里的一行像 `PageScaffold` 里的一块：没有行底、没有分隔线、不缩进，边距由内容自己管。
    /// 提示、骨架、空状态、失败提示这类不属于某一组行的内容用它。
    public func listBlock() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    /// groupedListRow 把 `List` 里的一行画成 `GroupedSection` 里的一行：`surface` 底、一组的首尾是 `Radius.card` 的圆角、
    /// 行间一条发丝线（从 `separatorInset` 起）。要有滑动操作的列表只能用 `List`，而 `List` 的分组样式圆角是系统定的，
    /// 与别的页面的卡片对不上，所以用普通样式的 `List`（加 `cardListStyle()`，左右留边）自己画：
    /// 同一组的每一行都传各自的位置，内容自己留左右的内边距。
    public func groupedListRow(_ position: GroupedListPosition, separatorInset: CGFloat = Spacing.lg) -> some View {
        // 内容也按同样的形状裁一下：按下时的高亮是个矩形，不裁会在圆角外露出四个角。
        clipShape(position.shape)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(GroupedListRowBackground(position: position, separatorInset: separatorInset))
    }
}

/// GroupedListRowBackground 是一行的底：形状随位置，非末行的底边画一条发丝线。
private struct GroupedListRowBackground: View {
    let position: GroupedListPosition
    let separatorInset: CGFloat
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ZStack(alignment: .bottom) {
            position.shape.fill(Token.surface)
            if position.hasSeparator {
                Rectangle()
                    .fill(Token.line)
                    .frame(height: 1 / displayScale)
                    .padding(.leading, separatorInset)
            }
        }
    }
}
