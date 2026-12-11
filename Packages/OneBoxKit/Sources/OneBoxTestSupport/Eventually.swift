/// eventually 反复检查条件，直到成立或超时，返回最终是否成立。
/// 异步任务的效果（事件到了、计时器挂上了）不在调用返回的那一刻出现，测试不能假设它「已经发生」，也不该靠固定的 sleep 去猜；
/// 用法：`#expect(await eventually { received.count == 3 })`。
public func eventually(
    timeout: Duration = .seconds(5),
    isolation: isolated (any Actor)? = #isolation,
    _ condition: () async -> Bool
) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: timeout)
    while true {
        if await condition() { return true }
        if clock.now >= deadline { return false }
        try? await Task.sleep(for: .milliseconds(1))
    }
}

/// settle 取消任务并等它收场。
/// 被测代码出了回归时，原本该结束的任务（比如等一个永不回话的桩）会一直挂着；先取消再等，失败才能如实报出来，而不是卡死整轮测试。
/// 任务本来就结束了的话，取消没有任何影响。
public func settle<Success: Sendable, Failure: Error>(_ task: Task<Success, Failure>) async {
    task.cancel()
    _ = await task.result
}
