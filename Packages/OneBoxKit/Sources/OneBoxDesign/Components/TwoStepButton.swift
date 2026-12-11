import Observation
import SwiftUI

/// TwoStepController 是两步确认的状态机，对应 Web 下单表单的「点一下挂单、再点一下确认」（`OrderForm.vue`）：
/// 第一次点击只进入确认态，十秒内不确认就当作没点过（确认键不该一直挂在那里，等着被下一次不经意的点击碰到），
/// 确认态里再点一下才真的去做。和界面分开，所以能脱离界面、用手动时钟单测。
@MainActor @Observable
public final class TwoStepController {
    /// confirmWindow 是确认态停多久。
    static let confirmWindow: Duration = .seconds(10)

    /// isArmed 为真表示在确认态：按钮该换成确认的样子，再点一下就执行。
    public private(set) var isArmed = false

    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private let clock: any Clock<Duration>

    public init(clock: any Clock<Duration> = ContinuousClock()) {
        self.clock = clock
    }

    /// tap 处理一次点击，返回调用方此刻该不该去做那件事：
    /// 不在确认态时进入确认态并开始计时，返回 false；在确认态时复原并返回 true。
    /// 状态在同一步里翻转，所以同一刻连点两下只有一下会得到 true。
    public func tap() -> Bool {
        if isArmed {
            cancel()
            return true
        }
        isArmed = true
        timer = Task { [weak self, clock] in
            do { try await clock.sleep(for: Self.confirmWindow) } catch { return }
            // 睡醒与被撤销可能前后脚：撤销过的就是已经确认或取消了，不能再去动新一轮的确认态。
            guard !Task.isCancelled else { return }
            self?.cancel()
        }
        return false
    }

    /// cancel 立刻回到非确认态并撤掉计时器。按键上写的东西变了、按键不能用了、页面离开了，都该调它：
    /// 旧的「是」不能拿去确认新的内容。
    public func cancel() {
        timer?.cancel()
        timer = nil
        isArmed = false
    }
}

/// TwoStepButton 是高风险动作的两步按钮：第一次点击变成「确认」并多出一个「取消」，十秒后自动复原，再点一下才执行。
/// 用于币安开仓、重启与关机、清空这类不能点错的事；删除类走滑动加系统的确认框，不用它。
public struct TwoStepButton: View {
    private let title: String
    private let confirmTitle: String
    private let variant: ButtonVariant
    private let isLoading: Bool
    private let resetKey: AnyHashable
    private let armedElsewhere: Bool
    private let onArmedChange: (@MainActor (Bool) -> Void)?
    private let action: @MainActor () -> Void

    @State private var step = TwoStepController()
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// init 的 `resetKey` 是「这次确认针对的内容」：它一变，已经进入的确认态立刻作废（对应 Web 里改了任何一项就取消确认）。
    /// 并排的几个按钮要保证同一时刻只问一个：每个按钮用 `onArmedChange`（进入、离开确认态时调用）告诉调用方是谁在问，
    /// 再把「别的按钮在问」作为 `armedElsewhere` 传回来，它变成真的那一刻，自己已经进入的确认态作废。
    /// 这个值不能借 `resetKey` 传：`resetKey` 往哪个方向变都会作废，轮到自己进入确认态时「别人在问」恰好变回假，自己的确认态就被一并作废了。
    public init(
        _ title: String, confirmTitle: String = "确认", variant: ButtonVariant = .primary, isLoading: Bool = false,
        resetKey: AnyHashable = 0, armedElsewhere: Bool = false, onArmedChange: (@MainActor (Bool) -> Void)? = nil,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.confirmTitle = confirmTitle
        self.variant = variant
        self.isLoading = isLoading
        self.resetKey = resetKey
        self.armedElsewhere = armedElsewhere
        self.onArmedChange = onArmedChange
        self.action = action
    }

    public var body: some View {
        HStack(spacing: Spacing.sm) {
            OneBoxButton(
                step.isArmed ? confirmTitle : title, variant: step.isArmed ? armedVariant : variant,
                isLoading: isLoading, fullWidth: true
            ) {
                if step.tap() { action() }
            }
            if step.isArmed {
                OneBoxButton("取消", variant: .plain) { step.cancel() }
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : Motion.snappy, value: step.isArmed)
        // 进入确认态给一下「警告」，提醒这一步是最后一道关；确认之后的结果另有提示，不在这里重复。
        .haptic(trigger: step.isArmed) { _, armed in armed ? .warning : nil }
        .onChange(of: resetKey) { step.cancel() }
        .onChange(of: armedElsewhere) { if armedElsewhere { step.cancel() } }
        .onChange(of: isEnabled) { if !isEnabled { step.cancel() } }
        .onChange(of: step.isArmed) {
            if step.isArmed { AccessibilityNotification.Announcement(confirmTitle).post() }
            onArmedChange?(step.isArmed)
        }
        .onDisappear { step.cancel() }
    }

    /// armedVariant 是确认那一步的长相：危险动作到这一步才换成实心红，其余与第一步同色，免得像换了个动作。
    private var armedVariant: ButtonVariant {
        variant == .danger ? .dangerSolid : variant
    }
}
