import Foundation
import OneBoxCore
import Synchronization

@testable import ToolWeizhang

/// MemoryVideo 是内存里的假视频文件：上传引擎只认 `VideoFile`，测试不必碰磁盘。
struct MemoryVideo: VideoFile {
    var name = "DRIVE0001.MP4"
    var size: Int64
    var lastModified: Int64 = 1_700_000_000_000

    func read(offset: Int64, length: Int) async throws -> Data {
        let end = min(size, offset + Int64(length))
        return Data(count: Int(max(0, end - offset)))
    }
}

/// Latch 是一道门：`wait` 停在门口，直到有人 `open`。测试靠它让两个并发的动作按指定的先后发生，不靠碰运气的睡眠。
/// 它故意不响应取消：模拟「请求已经发出、取消时对面还没回」。
actor Latch {
    private var opened = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func open() {
        opened = true
        for waiter in waiters { waiter.resume() }
        waiters = []
    }

    func wait() async {
        if opened { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}

/// Recorder 按次序记下发生过的事。
actor Recorder<Value: Sendable> {
    private(set) var items: [Value] = []

    func add(_ item: Value) { items.append(item) }
}

/// TaskBox 让还没造好的任务也能被它自己的回调取消。
actor TaskBox<Success: Sendable, Failure: Error> {
    private var task: Task<Success, Failure>?

    func set(_ task: Task<Success, Failure>) { self.task = task }

    /// cancel 等任务放进来再取消它：回调可能比 `set` 先到。
    func cancel() async {
        while task == nil { await Task.yield() }
        task?.cancel()
    }
}

/// FakeUploadServer 是一台最简的「服务器」：记下收到的分片，像真的一样回报进度；
/// 三个钩子让测试在创建、收片、删除之前插手，让它失败、变慢或停住。
actor FakeUploadServer: WeizhangUploadAPI {
    struct Put: Equatable {
        let index: Int
        let length: Int
    }

    /// Answers 是服务器怎么回答：老实说、只说这一片、或者什么也记不住。
    enum Answers: Sendable {
        case honest
        /// onlyTheChunkJustSent 的回答里只有刚传的这一片：并发时先落地的那一片的回答还没把后落地的算进去。
        case onlyTheChunkJustSent
        /// forgetful 收下分片却不记账：永远报告还缺分片。
        case forgetful
    }

    let id = String(repeating: "a", count: 32)
    let size: Int64
    let chunkSize: Int
    private let answers: Answers
    private let beforeCreate: @Sendable () async throws -> Void
    private let beforePut: @Sendable (_ index: Int, _ attempt: Int) async throws -> Void
    private let beforeDelete: @Sendable () async throws -> Void

    private(set) var received: Set<Int>
    private(set) var created: [WeizhangUploadInput] = []
    private(set) var puts: [Put] = []
    private(set) var putCalls = 0
    private(set) var checks = 0
    private(set) var deleted: [String] = []
    private(set) var peakInFlight = 0
    private var inFlight = 0
    private var attempts: [Int: Int] = [:]

    init(
        size: Int64, chunkSize: Int = 10, received: Set<Int> = [], answers: Answers = .honest,
        beforeCreate: @escaping @Sendable () async throws -> Void = {},
        beforePut: @escaping @Sendable (_ index: Int, _ attempt: Int) async throws -> Void = { _, _ in },
        beforeDelete: @escaping @Sendable () async throws -> Void = {}
    ) {
        self.size = size
        self.chunkSize = chunkSize
        self.received = received
        self.answers = answers
        self.beforeCreate = beforeCreate
        self.beforePut = beforePut
        self.beforeDelete = beforeDelete
    }

    var totalChunks: Int { Int((size + Int64(chunkSize) - 1) / Int64(chunkSize)) }

    private func view(received list: [Int]? = nil) -> WeizhangUploadSession {
        let have = list ?? received.sorted()
        return WeizhangUploadSession(
            id: id, name: "DRIVE0001.MP4", size: size, chunkSize: chunkSize, totalChunks: totalChunks, received: have,
            complete: received.count == totalChunks)
    }

    func createUpload(_ input: WeizhangUploadInput) async throws -> WeizhangUploadSession {
        created.append(input)
        try await beforeCreate()
        return view()
    }

    func upload(id: String) async throws -> WeizhangUploadSession {
        checks += 1
        return view()
    }

    func putChunk(id: String, index: Int, bytes: Data) async throws -> WeizhangUploadSession {
        putCalls += 1
        attempts[index, default: 0] += 1
        let attempt = attempts[index] ?? 1
        inFlight += 1
        peakInFlight = max(peakInFlight, inFlight)
        defer { inFlight -= 1 }
        try await beforePut(index, attempt)
        puts.append(Put(index: index, length: bytes.count))
        switch answers {
        case .forgetful:
            return view()
        case .onlyTheChunkJustSent:
            received.insert(index)
            return WeizhangUploadSession(
                id: self.id, name: "DRIVE0001.MP4", size: size, chunkSize: chunkSize, totalChunks: totalChunks,
                received: [index], complete: false)
        case .honest:
            received.insert(index)
            return view()
        }
    }

    func deleteUpload(id: String) async throws {
        try await beforeDelete()
        deleted.append(id)
    }
}

/// Flag 是一个能在 `@Sendable` 闭包里翻转的开关：测试里「网络断了」「网络回来了」靠它切换。
final class Flag: Sendable {
    private let value: Mutex<Bool>

    init(_ initial: Bool = false) { value = Mutex(initial) }

    var isOn: Bool { value.withLock { $0 } }

    func set(_ on: Bool) { value.withLock { $0 = on } }

    /// take 在开关开着时把它关掉并返回真：让某件事只发生一次。
    func take() -> Bool {
        value.withLock { current in
            defer { current = false }
            return current
        }
    }
}

// MARK: 样例数据

func sampleFrameResult(
    time: String = "2026-12-06 08:11:30", hasGPS: Bool = true, lat: Double = 22.5, lng: Double = 113.5,
    timeText: String = "2026-12-06 08:11:30", gpsText: String = "E113.5000 N22.5000"
) -> WeizhangFrameResult {
    WeizhangFrameResult(time: time, hasGPS: hasGPS, lat: lat, lng: lng, timeText: timeText, gpsText: gpsText)
}

func sampleFrame(time: Double = 0) -> CapturedFrame {
    CapturedFrame(jpeg: Data([0xFF, 0xD8, 0xFF, 0xD9]), time: time, width: 3840, height: 2160)
}
