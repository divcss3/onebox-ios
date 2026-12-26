import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

// 机箱与插座的样例数据（明显是假的）：与 Web 的 `fixtures.ts` 同一份，默认值一样，两边的断言才能逐条对着看。

let sampleCaseReading = CaseReading(temperature: 31.4, humidity: 45.2, age: 3)

/// makeCaseHistory 造一份机箱曲线：`now` 往前每个步长一个点，最后三个点的温度依次是 30、31、31.4。
/// `points` 不给就用这三个点；给了（包括空数组）就用给的。
func makeCaseHistory(
    range: CaseRange = .day, now: Int = monitorNow,
    sensor: CaseSensor = CaseSensor(state: "ok", message: ""),
    reading: CaseReading? = sampleCaseReading, points: [CasePoint]? = nil
) -> CaseHistory {
    let step = range == .day ? 300 : 900
    let end = now - now % step
    let defaults = [30.0, 31.0, 31.4].enumerated().map { index, temp in
        CasePoint(t: end - (2 - index) * step, temp: temp, rh: 40 + Double(index) * 2.6)
    }
    return CaseHistory(
        range: range.rawValue, step: step, now: now, sensor: sensor, reading: reading, points: points ?? defaults)
}

/// sampleMonths 是按月的样例：保留窗口 2025-12 到 2026-11 共 12 个月，只有最后两个月有记录。
let sampleMonths = makeUsage(
    by: "month", month: "",
    rows: [UsageRow(key: "2026-10", kwh: 20), UsageRow(key: "2026-11", kwh: 12.345)])

/// sampleDays 是某个月里每天的用电量：当月（`nil` 或 2026-11）是默认的那两天，别的月份只记了 15 号。
func sampleDays(of month: String?) -> Usage {
    guard let month, month != "2026-11" else { return makeUsage() }
    return makeUsage(month: month, rows: [UsageRow(key: "\(month)-15", kwh: 0.3)])
}

let sampleMeterReading = MeterReading(power: 48.2, voltage: 226.1, current: 0.215, energy: 123.456, age: 3)

/// makeMeterStatus 造一份插座状态：接收口开着、一个插座连着、刚刚报过 48.2 W。
func makeMeterStatus(
    listening: Bool = true, address: String = "0.0.0.0:1883", listenError: String = "", clients: Int = 1,
    reading: MeterReading? = sampleMeterReading, today: String = "2026-11-27", todayKWh: Double = 0.512,
    monthKWh: Double = 12.345
) -> MeterStatus {
    MeterStatus(
        listening: listening, address: address, listenError: listenError, clients: clients, reading: reading,
        today: today, todayKWh: todayKWh, monthKWh: monthKWh)
}

/// makePowerHistory 造一份功率曲线：`now` 往前每分钟一个点，共 `count` 个，每个点的功率由 `watts` 按序号给出。
func makePowerHistory(now: Int = monitorNow, count: Int, watts: (Int) -> Double = { _ in 48.2 }) -> PowerHistory {
    let end = now - now % 60
    return PowerHistory(
        step: 60, now: now,
        points: (0..<count).map { PowerPoint(t: end - (count - 1 - $0) * 60, w: watts($0)) })
}

/// makeUsage 造一份用电量：默认是 2026 年 11 月按日，今天 27 号，有两天的记录。
func makeUsage(
    by: String = "day", month: String = "2026-11", from: String = "2025-12", to: String = "2026-11",
    today: String = "2026-11-27",
    rows: [UsageRow] = [UsageRow(key: "2026-11-26", kwh: 0.4), UsageRow(key: "2026-11-27", kwh: 0.512)]
) -> Usage {
    Usage(by: by, month: month, from: from, to: to, today: today, rows: rows)
}

// MARK: 假接口

/// ScriptedCaseAPI 是按剧本回答的机箱假接口：读取能停在半路，并记下被调了几次、带什么参数。
@MainActor
final class ScriptedCaseAPI: CaseAPI {
    /// answer 决定「读机箱曲线」回什么，默认回与请求范围一致的三点曲线。回答在请求发出的那一刻就定下，挂起不改变它。
    var answer: (CaseRange) -> Result<CaseHistory, ApiError> = { .success(makeCaseHistory(range: $0)) }
    /// throwsCancellation 为真时读取直接抛 `CancellationError`，而任务本身并没有被取消：某些封装会这样收场。
    var throwsCancellation = false
    let hold = Hold()

    private(set) var requests: [CaseRange] = []

    func caseHistory(range: CaseRange) async throws -> CaseHistory {
        requests.append(range)
        let result = answer(range)
        await hold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }
}

/// UnexpectedFailure 是不属于服务器的失败（相当于代码里的 bug）：页面不该把它的字面内容讲给用户。
struct UnexpectedFailure: Error, CustomStringConvertible {
    var description: String { "x is not a function" }
}

/// ScriptedMeterAPI 是按剧本回答的插座假接口：三个读取各自能停在半路，并各自记下请求。
@MainActor
final class ScriptedMeterAPI: MeterAPI {
    struct UsageRequest: Equatable {
        let by: UsageBy
        let month: String?
    }

    var statusAnswer: Result<MeterStatus, ApiError> = .success(makeMeterStatus())
    /// powerAnswer 决定「读功率曲线」回什么，默认回最后三分钟依次是 40、41、42 瓦的一段（与 Web 的测试一致）。
    var powerAnswer: (Int?) -> Result<PowerHistory, ApiError> = { _ in
        .success(makePowerHistory(count: 3, watts: { 40 + Double($0) }))
    }
    /// usageAnswer 决定「读用电量」回什么，默认按请求的口径回一份样例。
    var usageAnswer: (UsageBy, String?) -> Result<Usage, ApiError> = { by, month in
        .success(by == .month ? sampleMonths : sampleDays(of: month))
    }
    var throwsCancellation = false
    /// unexpectedFailure 为真时三个读取都抛 `UnexpectedFailure`。
    var unexpectedFailure = false

    let holdStatus = Hold()
    let holdPower = Hold()
    let holdUsage = Hold()

    private(set) var statusCalls = 0
    private(set) var powerRequests: [Int?] = []
    private(set) var usageRequests: [UsageRequest] = []
    private(set) var statusDevices: [MeterDevice] = []
    private(set) var powerDevices: [MeterDevice] = []
    private(set) var usageDevices: [MeterDevice] = []

    func status(device: MeterDevice) async throws -> MeterStatus {
        statusCalls += 1
        statusDevices.append(device)
        let result = statusAnswer
        await holdStatus.wait()
        if throwsCancellation { throw CancellationError() }
        if unexpectedFailure { throw UnexpectedFailure() }
        return try result.get()
    }

    func power(since: Int?, device: MeterDevice) async throws -> PowerHistory {
        powerRequests.append(since)
        powerDevices.append(device)
        let result = powerAnswer(since)
        await holdPower.wait()
        if throwsCancellation { throw CancellationError() }
        if unexpectedFailure { throw UnexpectedFailure() }
        return try result.get()
    }

    func usage(by: UsageBy, month: String?, device: MeterDevice) async throws -> Usage {
        usageRequests.append(UsageRequest(by: by, month: month))
        usageDevices.append(device)
        let result = usageAnswer(by, month)
        await holdUsage.wait()
        if throwsCancellation { throw CancellationError() }
        if unexpectedFailure { throw UnexpectedFailure() }
        return try result.get()
    }
}
