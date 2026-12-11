import OneBoxDesign
import SwiftUI

/// LaunchView 是启动时读钥匙串、问服务器「我是谁」的这一小会儿显示的画面：底色与系统的启动画面一样（`LaunchBackground`），
/// 中间只有一个转圈，换成真正的界面时不闪。
struct LaunchView: View {
    var body: some View {
        ProgressView()
            .controlSize(.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Token.canvas.ignoresSafeArea())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("正在启动")
            .accessibilityIdentifier("launch")
    }
}
