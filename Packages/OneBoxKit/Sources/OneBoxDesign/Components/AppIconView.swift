import SwiftUI
import UIKit

/// ToolIconLibrary 从 App 包里取应用图标：Web 的 `public/icons/<id>.webp` 作为文件夹引用整个打进了 App，不复制、不转换。
@MainActor
enum ToolIconLibrary {
    private static var loaded: [String: UIImage?] = [:]

    /// image 返回应用 `toolID` 的图标；包里没有就是 nil（读过一次的结果，有没有都记住，不反复读盘）。
    static func image(for toolID: String, in bundle: Bundle = .main) -> UIImage? {
        let key = "\(bundle.bundlePath)#\(toolID)"
        if let cached = loaded[key] { return cached }
        let image = bundle.path(forResource: toolID, ofType: "webp", inDirectory: "icons")
            .flatMap { UIImage(contentsOfFile: $0) }
        loaded[key] = .some(image)
        return image
    }
}

/// AppIconView 画一个应用的图标，对应 Web 的 `AppIcon`：图标图片来自包里的 `icons/<id>.webp`；
/// 读不到（还没有图标的新应用、测试进程里）就退回一个系统符号，不留空。圆角与 Web 同一个比例（四分之一边长），用连续曲线。
public struct AppIconView: View {
    /// cornerRatio 是圆角占边长的比例：Web 的 `rounded-md`（24 的 6）与 `rounded-card`（64 的 16）都是它。
    public static let cornerRatio: CGFloat = 0.25

    private let toolID: String
    private let size: CGFloat

    /// init 的 `size` 默认 28 pt；「更多」的应用列表按字号放大到 30 pt 上下。
    public init(toolID: String, size: CGFloat = 28) {
        self.toolID = toolID
        self.size = size
    }

    public var body: some View {
        Group {
            if let image = ToolIconLibrary.image(for: toolID) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "square.grid.2x2")
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.25)
                    .foregroundStyle(.inkSoft)
                    .background(Token.shade.opacity(0.06))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * Self.cornerRatio, style: .continuous))
        .accessibilityHidden(true)
    }
}
