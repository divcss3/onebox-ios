import OneBoxDesign
import SwiftUI

/// MonitorPlaceholder 是第一次读到之前的骨架：资源概览的四张读数卡（CPU、内存、网络、磁盘）各占一块，
/// 比一行「正在加载…」更像将要出现的页面；读到之后换成真的卡片。
struct MonitorPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            OneBoxCard { LoadingPlaceholder(rows: 3) }
            OneBoxCard { LoadingPlaceholder(rows: 3) }
            OneBoxCard { LoadingPlaceholder(rows: 2) }
            OneBoxCard { LoadingPlaceholder(rows: 2) }
        }
    }
}
