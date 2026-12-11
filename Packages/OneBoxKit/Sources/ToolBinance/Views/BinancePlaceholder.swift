import OneBoxDesign
import SwiftUI

/// BinancePlaceholder 是第一次读还没回来时的骨架：行情与两个方向各占一块，读到之后换成真卡片，页面不跳。
/// 读失败时不摆（横幅已经写了原因与「重试」）。
struct BinancePlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            OneBoxCard { LoadingPlaceholder(rows: 3) }
            OneBoxCard { LoadingPlaceholder(rows: 2) }
            OneBoxCard { LoadingPlaceholder(rows: 2) }
        }
    }
}
