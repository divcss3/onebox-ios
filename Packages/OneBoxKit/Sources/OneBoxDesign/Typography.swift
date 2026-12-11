import SwiftUI

/// Typography 是字体的语义层级：只用系统的文本样式（`.body`、`.subheadline`…），所以都跟着「动态字体」缩放；
/// 页面里不写固定字号。数字一律等宽数字（`monospacedDigit`），读数刷新时不会左右抖。
/// 它们是函数式的计算属性，因为 `Font` 在严格并发下不能当全局常量存。
public enum Typography {
    /// display 是一页里最醒目的读数：汇总金额、净值。
    public static var display: Font { .largeTitle.weight(.bold).monospacedDigit() }
    /// title 是弹层与空状态的标题。
    public static var title: Font { .title2.weight(.semibold) }
    /// cardTitle 是卡片与分组里的小标题。
    public static var cardTitle: Font { .headline }
    /// rowTitle 是列表行的主文字。
    public static var rowTitle: Font { .body }
    /// rowDetail 是行的副标题与右侧的值。
    public static var rowDetail: Font { .subheadline }
    /// figure 是卡片里的数字读数。
    public static var figure: Font { .title3.weight(.semibold).monospacedDigit() }
    /// note 是分组外的小标题与脚注。
    public static var note: Font { .footnote }
    /// caption 是最小的一档：标签、时间戳。
    public static var caption: Font { .caption }
}
