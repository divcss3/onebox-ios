import OneBoxDesign
import SwiftUI
import UIKit

/// FundTypeIconView 是基金名字前的小图标：景顺的基金是它家的 logo，跟踪指数的基金是写着指数的色块，认不出类型就什么都不画。
/// 两种都只是装饰：名字已经写明它跟踪什么，读屏不必再念一遍（与 Web 的 `aria-hidden` 一致）。
struct FundTypeIconView: View {
    let name: String

    var body: some View {
        switch FundType.of(name) {
        case .logo?:
            if let image = FundLogo.jingshun {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 24, height: 24)
                    .clipShape(.circle)
                    .overlay { Circle().strokeBorder(Token.shade.opacity(0.08), lineWidth: 1) }
                    .accessibilityHidden(true)
            }
        case .index(let text, let tone)?:
            IndexBadgeView(text: text, fill: tone.fill)
        case nil:
            EmptyView()
        }
    }
}

/// FundLogo 从 App 包里取景顺的标志：`Resources/jingshun.webp` 由工程直接打进 App。
/// 包里没有（比如包内单元测试的进程）就是 nil，名字前不留图标。
@MainActor
enum FundLogo {
    static let jingshun: UIImage? = Bundle.main.path(forResource: "jingshun", ofType: "webp")
        .flatMap { UIImage(contentsOfFile: $0) }
}

/// IndexBadgeView 是实心底色上写白字的小色块（纳指的「100」、标普的「500」）。
/// 白字不是自己指定的：Token 里没有「实心底色上的字」，界面代码也不许写 `.white`，
/// 所以借按钮样式——`.borderedProminent` 在染了色的底上一定配白字；它只负责画，不接收点按，读屏也不念。
private struct IndexBadgeView: View {
    let text: String
    let fill: Color

    var body: some View {
        Button {
        } label: {
            Text(verbatim: text)
                .font(.caption.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 20)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.mini)
        .tint(fill)
        // 类型徽标只是装饰，不跟着辅助功能字号放到挤占名字的宽度。
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension FundType.IndexTone {
    /// fill 是这一类指数的色块底色：与 Web 的 `bg-fund-*` 同一组 Token。
    var fill: Color {
        switch self {
        case .nasdaq: Token.fundNasdaq
        case .sp500: Token.fundSp500
        case .russell: Token.fundRussell
        }
    }
}
