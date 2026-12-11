import SwiftUI

/// ShadeLevel 是 `shade`（浅色是黑、深色是白）叠在底色上的几档浓度。同样的浓度在深色底上更看不出来，
/// 所以深色取得更浓一点；浅色的数值与 Web 里的 `shade/5`、`shade/8` 一致。
enum ShadeLevel {
    /// faint 是输入框这类「一块淡淡的底」。
    case faint
    /// soft 是骨架占位条与按下去的整行高亮。
    case soft

    /// opacity 是在当前明暗下该用的不透明度。
    func opacity(in scheme: ColorScheme) -> Double {
        switch (self, scheme) {
        case (.faint, .dark): 0.12
        case (.faint, _): 0.05
        case (.soft, .dark): 0.16
        case (.soft, _): 0.08
        }
    }
}
