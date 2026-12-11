import Foundation
import OneBoxCore

/// UserFacingError 是自己写好了给用户看的话的失败：界面可以原样显示，不必退到兜底句。
public protocol UserFacingError: Error {
    var userMessage: String { get }
}

/// weizhangUserMessage 是给用户看的失败原因：接口的失败与取画面、上传的失败都是写好的话，别的（程序自己的错）用兜底句。
/// 对应 Web `useReportEditor` 里的 `messageOf`。
func weizhangUserMessage(_ error: any Error, fallback: String) -> String {
    if let api = error as? ApiError { return api.message }
    if let known = error as? any UserFacingError { return known.userMessage }
    return fallback
}

/// VideoUploadIncomplete 是补传了几轮服务器仍说有分片没收到：多半不是网络的问题，让用户重新选视频。
public struct VideoUploadIncomplete: UserFacingError, Equatable {
    public init() {}

    public var userMessage: String { WeizhangMessages.uploadIncomplete }
}

/// VideoUploader 把视频分片传到服务器，对应 Web 的 `upload.ts`。
/// 会话编号由文件的名字、大小和修改时间决定（见后端），所以再选同一个文件、点「重试」之后，服务器上已有的分片不会重传。
/// 取消就是取消调用它的任务：在途的请求、重试前的等待都会立刻结束，抛 `CancellationError`。
public struct VideoUploader: Sendable {
    /// defaultConcurrency 是同时在途的分片数：跨隧道的每个请求都有往返延迟，并发才能把带宽用满。
    public static let defaultConcurrency = 3
    /// defaultRetryDelays 是一个分片失败后，各次重试之前等多久；用完了就放弃。
    public static let defaultRetryDelays: [Duration] = [.seconds(1), .seconds(3), .seconds(8)]
    /// maxPasses 是补传的轮数：先传缺的分片，传完向服务器核对，还缺就再补一轮；补了几轮还不齐，多半不是网络的问题。
    static let maxPasses = 3

    let api: any WeizhangUploadAPI
    let concurrency: Int
    let retryDelays: [Duration]
    let sleep: @Sendable (Duration) async throws -> Void

    public init(
        api: any WeizhangUploadAPI, concurrency: Int = VideoUploader.defaultConcurrency,
        retryDelays: [Duration] = VideoUploader.defaultRetryDelays,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.api = api
        self.concurrency = max(1, concurrency)
        self.retryDelays = retryDelays
        self.sleep = sleep
    }

    /// isRetryable 判断一次失败值不值得再试：偶发的、重试有希望的失败是断网、服务器忙、被限流。
    /// 400 之类说明请求本身有问题，重试多少次都一样。
    static func isRetryable(_ error: any Error) -> Bool {
        guard let error = error as? ApiError else { return false }
        return error.status == 0 || error.status == 408 || error.status == 429 || error.status >= 500
    }

    /// upload 把视频传完整，返回服务器上已经收齐的会话。
    /// `onSession` 在会话一建好（或接上原来的）就调用，早于第一个分片：调用方要靠它在传到一半时认得出该删哪个会话；
    /// `onProgress` 报服务器已经收到的字节数，同一个数不重复报。
    public func upload(
        _ file: any VideoFile,
        onSession: @escaping @Sendable (WeizhangUploadSession) async -> Void = { _ in },
        onProgress: @escaping @Sendable (WeizhangUploadProgress) async -> Void = { _ in }
    ) async throws -> WeizhangUploadSession {
        let relay = ProgressRelay(total: file.size, sink: onProgress)
        try Task.checkCancellation()
        var session = try await api.createUpload(
            WeizhangUploadInput(name: file.name, size: file.size, lastModified: file.lastModified))
        await onSession(session)
        if session.complete {
            await relay.report(file.size)
            return session
        }
        var pass = 0
        while pass < Self.maxPasses, !session.complete {
            session = try await sendMissing(file, session, relay)
            // 并发的分片里，先落地的那一片的回答还没把后落地的算进去：以服务器此刻的账为准。
            if !session.complete { session = try await api.upload(id: session.id) }
            pass += 1
        }
        guard session.complete else { throw VideoUploadIncomplete() }
        await relay.report(file.size)
        return session
    }

    /// sendMissing 把会话里服务器还没有的分片传上去，返回最后一次收到的会话状态（它不一定已经反映了所有并发的分片）。
    private func sendMissing(
        _ file: any VideoFile, _ session: WeizhangUploadSession, _ relay: ProgressRelay
    ) async throws -> WeizhangUploadSession {
        let have = Set(session.received)
        var queue: [Int] = []
        var sent: Int64 = 0
        for index in 0..<session.totalChunks {
            if have.contains(index) {
                sent += session.chunkLength(at: index)
            } else {
                queue.append(index)
            }
        }
        await relay.report(sent)

        let tally = ChunkTally(queue: queue, sent: sent, latest: session)
        do {
            // 一个分片彻底失败时，其余还在传的也没有意义了：任务组在第一个失败抛出时会取消剩下的。
            try await withThrowingTaskGroup(of: Void.self) { group in
                for _ in 0..<min(concurrency, queue.count) {
                    group.addTask {
                        while let index = await tally.next() {
                            try Task.checkCancellation()
                            let answer = try await sendChunk(file, session, index: index)
                            let total = await tally.finish(answer, length: session.chunkLength(at: index))
                            await relay.report(total)
                        }
                    }
                }
                // 不用 `waitForAll()`：它会等剩下的分片都传完才把错误抛出来，起不到「叫停」的作用；
                // 逐个取结果，第一个错误从闭包里抛出去，任务组才会取消还在传的其余分片。
                while try await group.next() != nil {}
            }
        } catch {
            // 调用方放弃之后，各分片的失败只是被叫停的副产品：让调用方看到的是它自己的取消。
            try Task.checkCancellation()
            throw error
        }
        try Task.checkCancellation()
        return await tally.latest
    }

    /// sendChunk 传一片，失败时按 `retryDelays` 等一等再试。这一片的字节只读一次，重试时重发同一份。
    private func sendChunk(_ file: any VideoFile, _ session: WeizhangUploadSession, index: Int) async throws
        -> WeizhangUploadSession
    {
        let bytes = try await file.read(
            offset: Int64(index) * Int64(session.chunkSize), length: Int(session.chunkLength(at: index)))
        var attempt = 0
        while true {
            do {
                return try await api.putChunk(id: session.id, index: index, bytes: bytes)
            } catch {
                guard !Task.isCancelled, attempt < retryDelays.count, Self.isRetryable(error) else { throw error }
                try await sleep(retryDelays[attempt])
                attempt += 1
            }
        }
    }
}

/// ChunkTally 是并发的几个传分片的任务共用的账：下一个该传哪一片、一共传了多少字节、最后一次听到的会话状态。
private actor ChunkTally {
    private var queue: [Int]
    private var sent: Int64
    private(set) var latest: WeizhangUploadSession

    init(queue: [Int], sent: Int64, latest: WeizhangUploadSession) {
        self.queue = queue
        self.sent = sent
        self.latest = latest
    }

    func next() -> Int? { queue.isEmpty ? nil : queue.removeFirst() }

    /// finish 记下一片传完了，返回此刻一共传了多少字节。
    func finish(_ answer: WeizhangUploadSession, length: Int64) -> Int64 {
        latest = answer
        sent += length
        return sent
    }
}

/// ProgressRelay 把进度交给调用方，只往前报：几轮补传之间、会话已经完整时，同一个数不必报两次；
/// 并发的分片各自算好累计字节数再来报，先算好的不一定先到，晚到的旧数不能让进度条往回跳。
actor ProgressRelay {
    private var last: Int64 = -1
    private let total: Int64
    private let sink: @Sendable (WeizhangUploadProgress) async -> Void

    init(total: Int64, sink: @escaping @Sendable (WeizhangUploadProgress) async -> Void) {
        self.total = total
        self.sink = sink
    }

    func report(_ sent: Int64) async {
        guard sent > last else { return }
        last = sent
        await sink(WeizhangUploadProgress(sent: sent, total: total))
    }
}
