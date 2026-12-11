import SwiftUI

/// PageAction 是导航栏右侧的一个页面级操作：只画图标，名字写在无障碍标签里。
/// 系统导航栏会把按钮的热区撑到 44 × 44 pt；一页放一到两个图标，再多的收进 `PageMenu`。
/// 操作在进行时 `isLoading` 置真：图标换成转圈、按钮暂时点不了，读屏的标签不变、多读一句「正在处理」。
/// 用法：`.toolbar { ToolbarItemGroup(placement: .topBarTrailing) { PageAction("添加基金", systemImage: "plus") { … } } }`，
/// 标识符照常用 `.accessibilityIdentifier` 加在它上面。
public struct PageAction: View {
    private let title: String
    private let systemImage: String
    private let isLoading: Bool
    private let action: @MainActor () -> Void

    public init(
        _ title: String, systemImage: String, isLoading: Bool = false, action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isLoading = isLoading
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            if isLoading {
                ProgressView()
            } else {
                Label(title, systemImage: systemImage)
            }
        }
        .labelStyle(.iconOnly)
        // 转圈替掉图标之后按钮不再有名字，标签要显式写回去。
        .accessibilityLabel(title)
        .accessibilityValue(isLoading ? "正在处理" : "")
        .disabled(isLoading)
    }
}

/// PageMenu 是导航栏右侧点开的菜单：放排序、筛选或放不下的次要操作，图标默认是「…」。
/// 菜单里的选项是普通的 `Button`、`Toggle`、`Picker`；当前选中的用 `Label(…, systemImage: "checkmark")` 标出来。
/// `value` 是菜单现在的取值（如「市值 ↓」），并进无障碍标签读成「名字，取值」：导航栏里的按钮收不到 `accessibilityValue`。
public struct PageMenu<Content: View>: View {
    private let title: String
    private let systemImage: String
    private let value: String?
    private let content: Content

    public init(
        _ title: String,
        systemImage: String = "ellipsis",
        value: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.value = value
        self.content = content()
    }

    public var body: some View {
        Menu {
            content
        } label: {
            Label(title, systemImage: systemImage)
        }
        .labelStyle(.iconOnly)
        .accessibilityLabel(value.map { "\(title)，\($0)" } ?? title)
    }
}
