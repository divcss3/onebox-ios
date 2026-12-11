import OneBoxDesign
import SwiftUI

/// ClashPlaceholder 是第一次读到之前的骨架：状态、运行模式、代理组各占一块，比一行「正在加载…」更像将要出现的页面；
/// 读到之后换成真的内容。读屏只读第一块的「正在加载…」，后面的占位对它是隐藏的，免得连听三遍。
struct ClashPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            OneBoxCard { LoadingPlaceholder(rows: 2) }
            Group {
                OneBoxCard { LoadingPlaceholder(rows: 2) }
                OneBoxCard { LoadingPlaceholder(rows: 4) }
            }
            .accessibilityHidden(true)
        }
    }
}
