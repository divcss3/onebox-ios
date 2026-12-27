import OneBoxDesign
import SwiftUI

/// PlacesSearchBar 是地图右下角最下面的控件（它上面是定位按钮）：平时是一枚圆形的玻璃「搜索」按钮，点开后同一块玻璃平滑撑成输入框，
/// 边打字边实时筛地图上的气泡；输入框里的 ✕ 只清空文字，右边的 ✕ 清空并收起。
struct PlacesSearchBar: View {
    @Binding var query: String
    @Binding var expanded: Bool
    /// focused 是输入框有没有键盘焦点：由地图页持有，离开这一页（进列表）时它要把键盘收掉。
    var focused: FocusState<Bool>.Binding
    /// onSubmit 在键盘上点「搜索」（键盘随之收起）时调用：把镜头摆到命中的地点上。
    let onSubmit: () -> Void

    @Namespace private var glass

    var body: some View {
        GlassGroup(spacing: Spacing.md) {
            HStack(spacing: Spacing.md) {
                if expanded {
                    field
                    closeButton
                } else {
                    Spacer(minLength: 0)
                    openButton
                }
            }
        }
        .animation(.smooth(duration: 0.38), value: expanded)
    }

    private var openButton: some View {
        Button {
            expanded = true
            // 输入框是这次状态变化才出现的，等它进了视图树再要焦点。
            Task { focused.wrappedValue = true }
        } label: {
            Image(systemName: "magnifyingglass").font(Typography.icon)
        }
        .buttonStyle(.floating)
        .glassEffectID("search", in: glass)
        .accessibilityLabel(PlacesCopy.searchOpen)
        .accessibilityIdentifier("places.search")
    }

    private var field: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "magnifyingglass").foregroundStyle(.inkSoft).accessibilityHidden(true)
            // 普通的 TextField、值直接显示；关掉自动纠错与首字母大写，免得搜索词被系统改写。
            TextField(PlacesCopy.searchPlaceholder, text: $query)
                .focused(focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit {
                    // 点键盘上的「搜索」：收起键盘，让结果显示在整张地图上。
                    focused.wrappedValue = false
                    onSubmit()
                }
                .accessibilityIdentifier("places.search.field")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.inkMuted)
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PlacesCopy.searchClear)
                .accessibilityIdentifier("places.search.clear")
            }
        }
        .padding(.horizontal, Spacing.lg)
        .frame(minHeight: 48)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular.interactive(), in: .capsule)
        .glassEffectID("search", in: glass)
    }

    private var closeButton: some View {
        Button {
            query = ""
            focused.wrappedValue = false
            expanded = false
        } label: {
            Image(systemName: "xmark").font(Typography.icon)
        }
        .buttonStyle(.floating)
        .glassEffectID("close", in: glass)
        .accessibilityLabel(PlacesCopy.searchClose)
        .accessibilityIdentifier("places.search.close")
    }
}
