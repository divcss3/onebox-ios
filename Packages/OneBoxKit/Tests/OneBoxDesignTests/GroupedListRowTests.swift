import Testing

@testable import OneBoxDesign

/// 行在一组里的位置决定圆角与分隔线：这里守的是换算，真正画出来的样子由界面测试的截图看。
struct GroupedListRowTests {
    @Test("一组只有一行时四个角都是圆的，没有分隔线")
    func onlyRowIsRoundedAllAround() {
        let position = GroupedListPosition(isFirst: true, isLast: true)
        #expect(position == .only)
        #expect(position.topRadius == Radius.card)
        #expect(position.bottomRadius == Radius.card)
        #expect(!position.hasSeparator)
    }

    @Test("第一行只有上面两个角是圆的，底边有分隔线")
    func firstRowRoundsTheTop() {
        let position = GroupedListPosition(isFirst: true, isLast: false)
        #expect(position == .first)
        #expect(position.topRadius == Radius.card)
        #expect(position.bottomRadius == 0)
        #expect(position.hasSeparator)
    }

    @Test("中间的行四个角都是直的，底边有分隔线")
    func middleRowIsSquare() {
        let position = GroupedListPosition(isFirst: false, isLast: false)
        #expect(position == .middle)
        #expect(position.topRadius == 0)
        #expect(position.bottomRadius == 0)
        #expect(position.hasSeparator)
    }

    @Test("最后一行只有下面两个角是圆的，底边没有分隔线")
    func lastRowRoundsTheBottom() {
        let position = GroupedListPosition(isFirst: false, isLast: true)
        #expect(position == .last)
        #expect(position.topRadius == 0)
        #expect(position.bottomRadius == Radius.card)
        #expect(!position.hasSeparator)
    }

    @Test("按序号与个数算位置：首、中、尾各一，单个就是 only")
    func positionFromIndexAndCount() {
        #expect(GroupedListPosition(index: 0, count: 1) == .only)
        #expect(GroupedListPosition(index: 0, count: 3) == .first)
        #expect(GroupedListPosition(index: 1, count: 3) == .middle)
        #expect(GroupedListPosition(index: 2, count: 3) == .last)
    }

    @Test("后面还跟着别的行（如「加载更多」）时，最后一个数据行不是这一组的尾")
    func trailingRowKeepsTheCardOpen() {
        #expect(GroupedListPosition(index: 2, count: 3, hasTrailingRow: true) == .middle)
        #expect(GroupedListPosition(index: 0, count: 1, hasTrailingRow: true) == .first)
    }
}
