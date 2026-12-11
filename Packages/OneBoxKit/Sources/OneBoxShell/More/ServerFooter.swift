import OneBoxDesign
import SwiftUI

/// ServerFooter 是「更多」页底部的一行小字：App 版本、服务器版本，走 IPv6 时再带一个标记，对应 Web 页脚的版本与 IPv6。
struct ServerFooter: View {
    let footer: ServerFooterModel
    let appVersion: String

    var body: some View {
        HStack(spacing: Spacing.sm) {
            // 大字号下一行放不下就折行，版本号一个字都不能省略。
            Text(footer.summary(appVersion: appVersion))
                .multilineTextAlignment(.center)
            // 标记不收缩：放不下时折行的是版本号，不是它。
            if footer.viaIPv6 {
                Chip("IPv6", tone: .neutral)
                    .accessibilityLabel("当前通过 IPv6 访问")
                    .accessibilityIdentifier("more.ipv6")
            }
        }
        .font(Typography.caption)
        .foregroundStyle(.inkSoft)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("more.footer")
    }
}
