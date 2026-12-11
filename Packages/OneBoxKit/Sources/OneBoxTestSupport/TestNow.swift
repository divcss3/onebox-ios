import Foundation
import OneBoxCore
import Synchronization

/// TestNow 是只由测试推进的「墙上时间」：门禁令牌的到期、验证码的冷却、静默敲门的节流都看它，真实时间不参与。
/// 与 `ManualClock` 分工不同：`ManualClock` 管「等多久」（睡眠与超时），它管「现在几点」（日期）。
public final class TestNow: Sendable {
    private let value: Mutex<Date>

    public init(_ start: Date) {
        value = Mutex(start)
    }

    /// date 是此刻。
    public var date: Date { value.withLock { $0 } }

    /// advance 把时间往后推 `seconds` 秒；传负数可以模拟系统时间被往回拨。
    public func advance(by seconds: TimeInterval) {
        value.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

/// RecordingAuthLog 收集认证事件，用来断言流程走过哪些步骤、日志里没有凭据。
public final class RecordingAuthLog: AuthLog {
    private let storage = Mutex<[AuthEvent]>([])

    public init() {}

    public func record(_ event: AuthEvent) { storage.withLock { $0.append(event) } }

    /// events 是已记录的全部事件，按先后排列。
    public var events: [AuthEvent] { storage.withLock { $0 } }

    /// text 是全部事件写成的文字，用来在里面找不该出现的东西。
    public var text: String { events.map(\.description).joined(separator: "\n") }
}
