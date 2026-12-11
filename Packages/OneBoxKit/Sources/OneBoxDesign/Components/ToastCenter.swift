import Observation

/// ToastCenter 管着屏幕上的提示，行为逐条对应 Web 的 `useToast.ts`：
/// 最多同时三条，来了第四条就挤掉最早的；同类型、同文案的提示已在屏幕上时不再叠一份，只重置它的倒计时
/// （网络不稳时几个请求会一起失败）；错误停 6 秒，其余停 4 秒，到点自己消失。
/// 整个应用共用一份，由外壳放在 `ToolContext` 里，唯一的 `ToastHost` 负责显示。
@MainActor @Observable
public final class ToastCenter {
    /// Kind 是提示的类型：决定图标、颜色与停留多久。
    public enum Kind: Sendable, Equatable {
        case success
        case info
        case error
    }

    public struct Toast: Identifiable, Sendable, Equatable {
        public let id: Int
        public let kind: Kind
        public let message: String
    }

    /// maxToasts 是屏幕上同时最多几条提示。
    static let maxToasts = 3
    /// duration 是成功与普通提示停留多久。
    static let duration: Duration = .seconds(4)
    /// errorDuration 是错误提示停留多久：要给人读完的时间，所以更久。
    static let errorDuration: Duration = .seconds(6)

    /// toasts 是此刻屏幕上的提示，最早的在前。
    public private(set) var toasts: [Toast] = []

    @ObservationIgnored private var timers: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private var nextID = 1
    @ObservationIgnored private let clock: any Clock<Duration>

    /// init 的 `clock` 只有测试会换：用手动时钟推进「过了几秒」，不真等。
    public init(clock: any Clock<Duration> = ContinuousClock()) {
        self.clock = clock
    }

    /// success、info、error 各弹一条提示，返回它的编号；同类型同文案的已在屏幕上时返回那一条的编号。
    @discardableResult public func success(_ message: String) -> Int { push(.success, message) }
    @discardableResult public func info(_ message: String) -> Int { push(.info, message) }
    @discardableResult public func error(_ message: String) -> Int { push(.error, message) }

    /// dismiss 让一条提示立即消失；编号不存在就什么也不做。
    public func dismiss(_ id: Int) {
        forget(id)
        toasts.removeAll { $0.id == id }
    }

    /// clear 清空全部提示。
    public func clear() {
        for id in Array(timers.keys) { forget(id) }
        toasts = []
    }

    private func push(_ kind: Kind, _ message: String) -> Int {
        if let existing = toasts.first(where: { $0.kind == kind && $0.message == message }) {
            arm(existing.id, kind)
            return existing.id
        }
        let toast = Toast(id: nextID, kind: kind, message: message)
        nextID += 1
        let kept = Array(toasts.suffix(Self.maxToasts - 1))
        for dropped in toasts where !kept.contains(dropped) { forget(dropped.id) }
        toasts = kept + [toast]
        arm(toast.id, kind)
        return toast.id
    }

    /// arm 给一条提示挂上（或重新挂上）倒计时；旧的倒计时先撤掉，期限从这一刻重新数。
    private func arm(_ id: Int, _ kind: Kind) {
        forget(id)
        let wait = kind == .error ? Self.errorDuration : Self.duration
        timers[id] = Task { [weak self, clock] in
            do { try await clock.sleep(for: wait) } catch { return }
            // 睡醒与被撤销可能前后脚：撤销过的就是被新的倒计时顶替了，不能再去消掉这条提示。
            guard !Task.isCancelled else { return }
            self?.dismiss(id)
        }
    }

    private func forget(_ id: Int) {
        timers.removeValue(forKey: id)?.cancel()
    }
}
