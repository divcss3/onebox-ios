import Synchronization

/// CallCounter 数回调被调用了几次，线程安全；用来断言「处理器只被触发一次」或「根本没被触发」。
public final class CallCounter: Sendable {
    private let value = Mutex(0)

    public init() {}

    public func increment() { value.withLock { $0 += 1 } }

    public var count: Int { value.withLock { $0 } }
}

/// Collector 按先后收下异步送来的值，线程安全；用来断言「事件按顺序到齐了」。
public final class Collector<Value: Sendable>: Sendable {
    private let storage = Mutex<[Value]>([])

    public init() {}

    public func append(_ value: Value) { storage.withLock { $0.append(value) } }

    public var values: [Value] { storage.withLock { $0 } }

    public var count: Int { storage.withLock { $0.count } }
}
