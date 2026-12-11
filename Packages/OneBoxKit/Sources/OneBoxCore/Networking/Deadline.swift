/// withDeadline 让 `work` 与一个倒计时赛跑：倒计时先到就放弃 `work`，按「请求超时」报。
/// 期限在赛跑开始前就定下，不受两个任务被调度的先后影响。`APIClient` 与 `GateService` 共用它，两处的超时说同一句话。
func withDeadline<Result: Sendable>(
    clock: any Clock<Duration>, _ limit: Duration, _ work: @escaping @Sendable () async throws -> Result
) async throws -> Result {
    let countdown = Countdown(clock: clock, after: limit)
    return try await withThrowingTaskGroup(of: Race<Result>.self) { group in
        group.addTask { .finished(try await work()) }
        group.addTask {
            try await countdown.wait()
            return .timedOut
        }
        defer { group.cancelAll() }
        guard let first = try await group.next() else { throw CancellationError() }
        switch first {
        case .finished(let value): return value
        case .timedOut: throw ApiError(status: 0, message: Messages.requestTimeout)
        }
    }
}

private enum Race<Value: Sendable>: Sendable {
    case finished(Value)
    case timedOut
}
