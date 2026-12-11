import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

// 样例数据（明显是假的）：与 Web 的 `fixtures.ts` 同一份，默认值一样，两边的断言才能逐条对着看。

let gib = 1024.0 * 1024 * 1024
let mib = 1024.0 * 1024

typealias JSONObject = [String: Any]

extension Dictionary where Key == String, Value == Any {
    /// set 按点号分隔的路径改一个嵌套的值（`"cpu.temperature"`）；要把值写成 JSON 的 null 就传 `NSNull()`。
    mutating func set(_ path: String, _ value: Any) {
        self = Self.updated(self, path.split(separator: ".").map(String.init)[...], value)
    }

    private static func updated(_ object: JSONObject, _ path: ArraySlice<String>, _ value: Any) -> JSONObject {
        guard let head = path.first else { return object }
        var copy = object
        copy[head] =
            path.count == 1 ? value : updated((object[head] as? JSONObject) ?? [:], path.dropFirst(), value)
        return copy
    }
}

func snapshotJSON() -> JSONObject {
    [
        "time": 1_700_000_000,
        "age": 0,
        "host": [
            "hostname": "box-1", "os": "linux", "platform": "debian", "platform_version": "12.7",
            "kernel": "6.1.0-26-amd64", "arch": "x86_64", "virtualization": "",
            "uptime": 3 * 86_400 + 4 * 3600 + 5 * 60,
        ] as JSONObject,
        "cpu": [
            "model": "Intel(R) Xeon(R) CPU", "physical_cores": 4, "logical_cores": 8, "usage": 33.3, "user": 20.1,
            "system": 10.2, "per_core": [10, 20, 30, 40, 50, 60, 70, 80], "load": [2.294, 2, 1.75],
            "temperature": 47.3,
        ] as JSONObject,
        "memory": [
            "total": 8 * gib, "used": 3 * gib, "cache": 2 * gib, "free": 3 * gib, "percent": 37.5,
            "swap_total": 2 * gib, "swap_used": 0.5 * gib, "swap_percent": 25,
        ] as JSONObject,
        "network": [
            "rx_rate": 1.5 * mib, "tx_rate": 340.0 * 1024, "rx_total": 12 * gib, "tx_total": 3 * gib,
            "tcp_established": 42,
            "interfaces": [
                [
                    "name": "eth0", "up": true, "addresses": ["192.168.1.2/24", "fe80::1/64"],
                    "mac": "02:42:ac:11:00:02", "mtu": 1500, "counted": true, "rx_rate": 1.5 * mib,
                    "tx_rate": 340.0 * 1024, "rx_total": 12 * gib, "tx_total": 3 * gib,
                ] as JSONObject,
                [
                    "name": "docker0", "up": false, "addresses": [String](), "mac": "", "mtu": 1500,
                    "counted": false, "rx_rate": 0, "tx_rate": 0, "rx_total": 0, "tx_total": 0,
                ] as JSONObject,
            ],
        ] as JSONObject,
        "disk": [
            "read_rate": 2 * mib, "write_rate": 512.0 * 1024, "read_iops": 120.4, "write_iops": 33,
            "partitions": [
                [
                    "mount": "/boot", "device": "/dev/sda1", "fstype": "ext4", "total": 0.5 * gib,
                    "used": 0.1 * gib, "free": 0.4 * gib, "percent": 20, "inode_percent": 1,
                ] as JSONObject,
                [
                    "mount": "/", "device": "/dev/sda2", "fstype": "ext4", "total": 100 * gib, "used": 46 * gib,
                    "free": 54 * gib, "percent": 46, "inode_percent": 12.5,
                ] as JSONObject,
                [
                    "mount": "/data", "device": "/dev/sdb1", "fstype": "xfs", "total": 500 * gib,
                    "used": 100 * gib, "free": 400 * gib, "percent": 20, "inode_percent": NSNull(),
                ] as JSONObject,
            ],
        ] as JSONObject,
    ]
}

/// makeSnapshot 造一份此刻的读数；`edit` 在解码前改 JSON，所以改出来的形状同样走一遍真实的解码。
func makeSnapshot(_ edit: (inout JSONObject) -> Void = { _ in }) throws -> Snapshot {
    var json = snapshotJSON()
    edit(&json)
    return try JSONDecoder().decode(Snapshot.self, from: JSONSerialization.data(withJSONObject: json))
}

func makePoint(
    _ t: Int, cpu: Double = 30, user: Double = 20, system: Double = 10, mem: Double = 40, cache: Double = 10,
    swap: Double = 0, rx: Double = 1000, tx: Double = 500, diskRead: Double = 2000, diskWrite: Double = 1000,
    load1: Double = 1.5
) -> HistoryPoint {
    HistoryPoint(
        t: t, cpu: cpu, user: user, system: system, mem: mem, cache: cache, swap: swap, rx: rx, tx: tx,
        diskRead: diskRead, diskWrite: diskWrite, load1: load1)
}

func stepSeconds(of range: HistoryRange) -> Int {
    switch range {
    case .live: 1
    case .hour: 10
    case .day: 60
    case .week: 300
    }
}

/// makeHistory 造一份历史：`now` 往前每个步长一个点，共 `count` 个，每个点的 cpu 由 `cpu` 按序号给出。
func makeHistory(
    _ range: HistoryRange, now: Int, count: Int, cpu: (Int) -> Double = { _ in 30 }
) -> History {
    let seconds = stepSeconds(of: range)
    let end = now - now % seconds
    return History(
        range: range.rawValue, step: seconds, now: now,
        points: (0..<count).map { makePoint(end - (count - 1 - $0) * seconds, cpu: cpu($0)) })
}

func makeProcess(
    _ pid: Int, name: String? = nil, user: String = "root", state: String = "sleep", cpu: Double = 1.2,
    mem: Double = 0.5, rss: Double = 40 * mib
) -> MonitorProcess {
    MonitorProcess(pid: pid, name: name ?? "proc-\(pid)", user: user, state: state, cpu: cpu, mem: mem, rss: rss)
}

func makeProcessList(
    _ processes: [MonitorProcess], total: Int? = nil, running: Int? = nil, matched: Int? = nil
) -> ProcessList {
    ProcessList(
        total: total ?? processes.count, running: running ?? processes.filter { $0.state == "running" }.count,
        matched: matched ?? processes.count, processes: processes)
}

/// monitorContext 造一份工具上下文；`api` 默认是没有任何桩的接口，用到了会得到一个明确的失败。
@MainActor
func monitorContext(api: APIClient = APIHarness().api, toasts: ToastCenter = ToastCenter()) -> ToolContext {
    ToolContext(
        api: api,
        identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
        server: ServerInfo(address: ServerAddress("https://box.example.test")!),
        tools: [], toasts: toasts)
}

let networkDown = ApiError(status: 0, message: "网络连接失败，请检查网络后重试")

// MARK: 假接口

/// monitorNow 是假服务器的「此刻」：历史里最后一个点就落在它上面。
let monitorNow = 1_700_000_000

/// sampleSnapshot 是不带任何改动的此刻读数。
let sampleSnapshot: Snapshot = {
    do { return try makeSnapshot() } catch { fatalError("样例读数解码失败：\(error)") }
}()

/// sampleProcessList 是一份有两个进程的列表：一个在睡、一个在跑。
let sampleProcessList = makeProcessList(
    [
        makeProcess(1, name: "systemd", user: "root", state: "sleep", cpu: 0.1, mem: 0.2, rss: 12 * mib),
        makeProcess(842, name: "nginx", user: "www-data", state: "running", cpu: 12.34, mem: 1.5, rss: 150 * mib),
    ], total: 120)

/// ScriptedMonitorAPI 是按剧本回答的假接口：读取各自能停在半路，也各自记下被调了几次、带什么参数。
@MainActor
final class ScriptedMonitorAPI: MonitorAPI {
    struct HistoryRequest: Equatable {
        let range: HistoryRange
        let since: Int?
    }

    /// snapshots 依次回答「读此刻」，用完后一直回最后一项。回答在请求发出的那一刻就定下，挂起不改变它。
    var snapshots: [Result<Snapshot, ApiError>] = [.success(sampleSnapshot)]
    /// historyAnswer 决定「读历史」回什么，默认回最后三个点的 CPU 依次是 10、20、30 的一段。
    var historyAnswer: (HistoryRange, Int?) -> Result<History, ApiError> = { range, _ in
        .success(makeHistory(range, now: monitorNow, count: 3, cpu: { Double(10 * ($0 + 1)) }))
    }
    /// historyFailure 不为空时「读历史」一律失败，优先于 `historyAnswer`。
    var historyFailure: ApiError?
    /// strayError 不为空时两个读取都抛它：不是服务器说的话，页面不该把它原样写出来。
    var strayError: (any Error)?
    /// throwsCancellation 为真时读取直接抛 `CancellationError`，而任务本身并没有被取消：某些封装会这样收场。
    var throwsCancellation = false

    let holdSnapshot = Hold()
    let holdHistory = Hold()

    private(set) var snapshotCalls = 0
    private(set) var historyRequests: [HistoryRequest] = []

    func snapshot() async throws -> Snapshot {
        snapshotCalls += 1
        let answer = snapshots[min(snapshotCalls - 1, snapshots.count - 1)]
        await holdSnapshot.wait()
        if throwsCancellation { throw CancellationError() }
        if let strayError { throw strayError }
        return try answer.get()
    }

    func history(range: HistoryRange, since: Int?) async throws -> History {
        historyRequests.append(HistoryRequest(range: range, since: since))
        let answer = historyFailure.map { Result<History, ApiError>.failure($0) } ?? historyAnswer(range, since)
        await holdHistory.wait()
        if throwsCancellation { throw CancellationError() }
        if let strayError { throw strayError }
        return try answer.get()
    }
}

/// ScriptedProcessAPI 是进程表用的假接口。
@MainActor
final class ScriptedProcessAPI: ProcessAPI {
    var answer: (ProcessQuery) -> Result<ProcessList, ApiError> = { _ in .success(sampleProcessList) }
    var throwsCancellation = false
    let hold = Hold()

    private(set) var requests: [ProcessQuery] = []
    private(set) var limits: [Int] = []

    func processes(_ query: ProcessQuery, limit: Int) async throws -> ProcessList {
        requests.append(query)
        limits.append(limit)
        let result = answer(query)
        await hold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }
}
