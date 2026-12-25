import OneBoxDesign
import SwiftUI

/// AuthScreen 是连接、登录与「连不上」三个整屏界面共用的版式：画布底色，内容在一列里居中，宽屏上不拉得太宽；
/// 内容放不下（大字号、键盘弹出）时可以滚动，往下拖也能收起键盘。
struct AuthScreen<Content: View>: View {
    /// columnWidth 是内容列的最大宽度：手机上占满，iPad 兼容模式下不至于把输入框拉成一条线。
    static var columnWidth: CGFloat { 448 }

    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content
                    .frame(maxWidth: Self.columnWidth)
                    .padding(24)
                    // 内容不够一屏时垂直居中；键盘弹出后屏幕变矮，这个最小高度跟着变小，内容自然滚动。
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Token.canvas.ignoresSafeArea())
    }
}

/// AuthHeader 是整屏界面顶上的标题与说明。标题是页面的标题，读屏软件按标题导航。
struct AuthHeader: View {
    let title: String
    let message: String
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Typography.display)
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("\(identifier).title")
            Text(message)
                .font(Typography.rowTitle)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("\(identifier).message")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
