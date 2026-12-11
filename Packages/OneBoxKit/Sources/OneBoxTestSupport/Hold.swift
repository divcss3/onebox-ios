/// Hold 是假接口里的一道闸：打开（`isOn`）之后经过它的请求都停在半路，直到 `release()`。
/// 测试才能在「请求在途」的时候做别的事，验证迟到的结果不会盖掉现状、同一刻连点只发一个请求。
@MainActor
public final class Hold {
    public var isOn = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    public init() {}

    /// count 是此刻停在闸前的请求数。
    public var count: Int { waiting.count }

    /// wait 在闸关着时直接放行，开着时停到被放走为止。
    public func wait() async {
        guard isOn else { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    /// release 放走所有停着的请求。
    public func release() {
        let now = waiting
        waiting = []
        for continuation in now { continuation.resume() }
    }

    /// releaseFirst 只放最早挂起的那一个，让测试能决定两个同时在途的请求谁先回来。
    public func releaseFirst() {
        guard !waiting.isEmpty else { return }
        waiting.removeFirst().resume()
    }
}
