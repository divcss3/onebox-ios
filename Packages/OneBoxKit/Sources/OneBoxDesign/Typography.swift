import SwiftUI

/// Typography 是字体的语义层级：只用系统的文本样式（`.subheadline`、`.footnote`…），所以都跟着「动态字体」缩放；
/// 页面里不写固定字号。字重也收在 Token 里：标题与关键数字最高半粗，普通数值用常规或中等，正文与说明保持常规。
/// 它们是函数式的计算属性，因为 `Font` 在严格并发下不能当全局常量存。
public enum Typography {
    /// display 是一页里唯一的最大读数（28 pt 半粗）：汇总金额、总市值。
    public static var display: Font { .title.weight(.semibold).monospacedDigit() }
    /// title 是弹层与空状态标题（20 pt 半粗）。
    public static var title: Font { .title3.weight(.semibold) }
    /// cardTitle 是卡片与分组的小标题、强调的行标题（15 pt 半粗）。
    public static var cardTitle: Font { .subheadline.weight(.semibold) }
    /// rowTitle 是行主文字、正文与主要数值（15 pt 常规）。
    public static var rowTitle: Font { .subheadline }
    /// rowDetail 是行副标题、右侧值与说明（13 pt 常规）。
    public static var rowDetail: Font { .footnote }
    /// figure 是卡片里的关键数字读数（17 pt 半粗），每张卡只突出一个。
    public static var figure: Font { .headline.monospacedDigit() }
    /// note 是分组外的小标题与脚注（13 pt 常规）。
    public static var note: Font { .footnote }
    /// caption 是最小的一档：徽标、计数、坐标轴刻度（12 pt 常规）。
    public static var caption: Font { .caption }
    /// icon 是独立的大图标（20 pt 常规），只用来给 SF Symbol 定尺寸，不作为文字。
    public static var icon: Font { .title3 }
    /// largeIcon 是空状态里的超大图标（34 pt 常规）。
    public static var largeIcon: Font { .largeTitle }
}
