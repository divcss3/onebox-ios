import OneBoxDesign
import SwiftUI

/// SystemFormCard 是设置页里的一块卡片：不透明的 `surface` 底，一层，里面直接是标签与输入框，不再套第二层底。
/// 左右内边距取 12 pt（通用卡片是 16 pt）：卡片圆角 26、输入框圆角 16，相差约 10 pt，框的圆角与卡片的圆角大致同心；
/// 手机上标签与输入框也多出 8 pt 写字的地方，不容易折行。上下仍留 16 pt，贴着顶边的标题不挤在圆角里。
struct SystemFormCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        OneBoxCard(padded: false) {
            content
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.lg)
        }
    }
}
