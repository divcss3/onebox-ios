import Synchronization

/// LatestGate 解决「晚到的旧响应盖掉新的」：每次发请求前领一张票，响应回来时先问这张票是不是最新的，
/// 不是就丢掉。典型用法是用户连续切换条件、或离开页面之后，慢的那次响应不应该再改界面。
public final class LatestGate: Sendable {
    /// Ticket 是领票时的序号；只能由 `begin()` 发出。
    public struct Ticket: Sendable, Equatable {
        fileprivate let serial: Int
    }

    private let latest = Mutex(0)

    public init() {}

    /// begin 领一张新票，同时让之前领的票全部作废。
    public func begin() -> Ticket {
        latest.withLock { serial in
            serial += 1
            return Ticket(serial: serial)
        }
    }

    /// isCurrent 判断票是不是此刻最新的一张。
    public func isCurrent(_ ticket: Ticket) -> Bool {
        latest.withLock { $0 == ticket.serial }
    }

    /// invalidate 让所有已领的票作废（比如页面离开时）；之后新领的票仍然有效。
    public func invalidate() {
        latest.withLock { $0 += 1 }
    }
}
