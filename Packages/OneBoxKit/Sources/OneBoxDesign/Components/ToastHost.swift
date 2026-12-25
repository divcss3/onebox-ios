import SwiftUI

/// ToastHost 把 `ToastCenter` 里的提示显示在屏幕底部，对应 Web 的 `ToastHost.vue`：玻璃胶囊（多行时是圆角矩形），
/// 带类型图标与「关闭提示」按钮；出现时用旁白朗读，所以看不见屏幕的人也能知道发生了什么。
/// 正式界面由 `ToastOverlayHost` 放进独立窗口、盖在弹层与系统 alert 之上；`View.toastHost(_:)` 只给设计样张用。
public struct ToastHost: View {
    private let center: ToastCenter

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.toastHitRegions) private var hitRegions

    public init(_ center: ToastCenter) {
        self.center = center
    }

    public var body: some View {
        VStack(spacing: Spacing.sm) {
            ForEach(center.toasts) { toast in
                ToastRow(toast: toast) { center.dismiss(toast.id) }
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .global)
                    } action: {
                        hitRegions?.set(toast.id, $0)
                    }
                    .onDisappear { hitRegions?.remove(toast.id) }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.bottom, Spacing.sm)
        .animation(reduceMotion ? nil : Motion.spring, value: center.toasts)
        // 新来一条才震：成功与失败各一种，普通提示不打扰；同一条重置倒计时、到点自己消失时都不震。
        .haptic(trigger: center.toasts) { old, new in
            guard let latest = new.last(where: { toast in !old.contains { $0.id == toast.id } }) else { return nil }
            switch latest.kind {
            case .success: return .success
            case .error: return .error
            case .info: return nil
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("通知")
    }
}

extension View {
    /// toastHost 把提示盖在这个视图的底部，只用于设计样张这类没有外壳的页面；正式界面用 `ToastOverlayHost`。
    public func toastHost(_ center: ToastCenter) -> some View {
        overlay(alignment: .bottom) { ToastHost(center) }
    }
}

/// ToastHitRegions 记着浮层窗口里真正会响应触摸的几块位置（窗口坐标）：提示卡片与它们的关闭按钮。
/// 承载 SwiftUI 的 `UIHostingController` 在整个铺满的范围里都自称命中，所以浮层窗口的 `hitTest` 只认这里登记的位置。
@MainActor
final class ToastHitRegions {
    private var rects: [Int: CGRect] = [:]

    func set(_ id: Int, _ rect: CGRect) { rects[id] = rect }
    func remove(_ id: Int) { rects.removeValue(forKey: id) }
    func clear() { rects.removeAll() }
    func contains(_ point: CGPoint) -> Bool { rects.values.contains { $0.contains(point) } }
}

extension EnvironmentValues {
    /// toastHitRegions 是浮层窗口交给 `ToastHost` 的触摸区域表；设计样张里没有这个环境值。
    @Entry var toastHitRegions: ToastHitRegions?
}

private struct ToastRow: View {
    let toast: ToastCenter.Toast
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: symbol)
                .font(Typography.icon)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(toast.message)
                .font(Typography.rowDetail)
                .foregroundStyle(.ink)
                .padding(.vertical, Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("\(kindLabel)：\(toast.message)")
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(Typography.note.weight(.medium))
                    .foregroundStyle(.inkSoft)
                    .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭提示")
            .accessibilityIdentifier("toast.dismiss")
        }
        .padding(.leading, Spacing.lg)
        .padding(.trailing, Spacing.xs)
        .frame(maxWidth: 420)
        .glassPanel(cornerRadius: Metrics.minTapTarget / 2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toast.\(kindKey)")
        .onAppear { AccessibilityNotification.Announcement(toast.message).post() }
    }

    private var symbol: String {
        switch toast.kind {
        case .success: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        case .error: "exclamationmark.circle.fill"
        }
    }

    private var tint: Color {
        switch toast.kind {
        case .success: Token.success
        case .info: Token.link
        case .error: Token.danger
        }
    }

    private var kindLabel: String {
        switch toast.kind {
        case .success: "成功"
        case .info: "提示"
        case .error: "错误"
        }
    }

    private var kindKey: String {
        switch toast.kind {
        case .success: "success"
        case .info: "info"
        case .error: "error"
        }
    }
}
