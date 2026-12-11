import SwiftUI

/// Spacing 是间距的语义档位（点）：页面里的 `padding` 与 `spacing` 只用这几档，全部落在 4 点的网格上，
/// 不在页面里散写数字，不同机型上的疏密才一致。
public enum Spacing {
    /// xs 是紧挨着的两样东西之间：图标与文字、标题与副标题。
    public static let xs: CGFloat = 4
    /// sm 是同一块里相邻的元素。
    public static let sm: CGFloat = 8
    /// md 是行的上下留白，与相关控件之间。
    public static let md: CGFloat = 12
    /// lg 是内容到容器边缘的距离，也是页面左右的边距。
    public static let lg: CGFloat = 16
    /// xl 是分组与分组之间。
    public static let xl: CGFloat = 24
    /// xxl 是整块的留白，比如空状态的上下。
    public static let xxl: CGFloat = 32
}
