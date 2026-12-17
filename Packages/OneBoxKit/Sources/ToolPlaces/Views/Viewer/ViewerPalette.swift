import OneBoxDesign
import UIKit

/// ViewerPalette 是 UIKit 舞台用的颜色：直接由 Token 转成动态 UIColor，系统切换深浅色时不用重建视图。
enum ViewerPalette {
    /// backdrop 是常规态的背景，浅色是浅灰、深色是黑。
    static var backdrop: UIColor { UIColor(Token.canvas) }
    /// scrim 是沉浸态盖在背景上的纯黑。
    static var scrim: UIColor { UIColor(Token.scrim) }
    /// ink 是播放键上图标的颜色。
    static var ink: UIColor { UIColor(Token.ink) }
    /// placeholder 是大图还没画好时垫着的淡淡底色。
    static var placeholder: UIColor { UIColor(Token.shade).withAlphaComponent(0.08) }
}
