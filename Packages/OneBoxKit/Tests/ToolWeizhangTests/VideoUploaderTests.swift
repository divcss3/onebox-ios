import Foundation
import OneBoxCore
import Testing

@testable import ToolWeizhang

/// 这些用例逐条对应 Web `upload.test.ts`：一台假服务器记下收到的分片，分片的大小是 10 字节，
/// 所以 25 字节的文件是三片（10、10、5）。重试的等待一律是零，不真的睡。
struct VideoUploaderTests {
    private func uploader(
        _ server: FakeUploadServer, concurrency: Int = 3, retryDelays: [Duration] = []
    ) -> VideoUploader {
        VideoUploader(api: server, concurrency: concurrency, retryDelays: retryDelays, sleep: { _ in })
    }

    private func progress(_ recorder: Recorder<WeizhangUploadProgress>)
        -> @Sendable (WeizhangUploadProgress) async -> Void
    {
        { await recorder.add($0) }
    }

    @Test("把文件的名字、大小、修改时间告诉服务器，再选同一个文件才认得出来")
    func describesTheFile() async throws {
        let server = FakeUploadServer(size: 25)

        _ = try await uploader(server).upload(MemoryVideo(size: 25))

        #expect(
            await server.created
                == [WeizhangUploadInput(name: "DRIVE0001.MP4", size: 25, lastModified: 1_700_000_000_000)])
    }

    @Test("发出第一个分片之前就告诉调用方会话编号，用户随时放弃都找得到该删哪个")
    func namesTheSessionBeforeSending() async throws {
        let server = FakeUploadServer(size: 25)
        let heard = Recorder<String>()

        _ = try await uploader(server, concurrency: 1).upload(
            MemoryVideo(size: 25),
            onSession: { session in await heard.add("\(session.id) after \(await server.puts.count) chunks") })

        #expect(await heard.items == ["\(server.id) after 0 chunks"])
    }

    @Test("服务器已经有整个文件时也报会话编号")
    func namesTheSessionWhenAlreadyComplete() async throws {
        let server = FakeUploadServer(size: 25, received: [0, 1, 2])
        let heard = Recorder<String>()

        _ = try await uploader(server).upload(MemoryVideo(size: 25), onSession: { await heard.add($0.id) })

        #expect(await heard.items.count == 1)
    }

    @Test("每片只传一次，最后一片短一些，进度一路报到整个文件")
    func sendsEveryChunkOnceAndReportsProgress() async throws {
        let server = FakeUploadServer(size: 25)
        let seen = Recorder<WeizhangUploadProgress>()

        let done = try await uploader(server, concurrency: 1).upload(MemoryVideo(size: 25), onProgress: progress(seen))

        #expect(
            await server.puts == [.init(index: 0, length: 10), .init(index: 1, length: 10), .init(index: 2, length: 5)])
        #expect(done.complete)
        #expect(await seen.items.map(\.sent) == [0, 10, 20, 25])
        #expect(await seen.items.allSatisfy { $0.total == 25 })
    }

    @Test("只传服务器还没有的分片，进度从已经有的算起")
    func sendsOnlyWhatIsMissing() async throws {
        let server = FakeUploadServer(size: 45, received: [0, 1, 3])
        let seen = Recorder<WeizhangUploadProgress>()

        _ = try await uploader(server, concurrency: 1).upload(MemoryVideo(size: 45), onProgress: progress(seen))

        #expect(await server.puts.map(\.index) == [2, 4])
        #expect(await seen.items.first == WeizhangUploadProgress(sent: 30, total: 45))
        #expect(await seen.items.last == WeizhangUploadProgress(sent: 45, total: 45))
    }

    @Test("服务器已经有整个文件时什么也不传")
    func sendsNothingWhenComplete() async throws {
        let server = FakeUploadServer(size: 25, received: [0, 1, 2])
        let seen = Recorder<WeizhangUploadProgress>()

        let done = try await uploader(server).upload(MemoryVideo(size: 25), onProgress: progress(seen))

        #expect(await server.puts.isEmpty)
        #expect(done.complete)
        #expect(await seen.items.last == WeizhangUploadProgress(sent: 25, total: 25))
    }

    @Test("同时在途的分片不超过给定的数")
    func keepsNoMoreInFlightThanTold() async throws {
        let server = FakeUploadServer(
            size: 100, beforePut: { _, _ in try await Task.sleep(for: .milliseconds(20)) })

        _ = try await uploader(server, concurrency: 3).upload(MemoryVideo(size: 100))

        #expect(await server.peakInFlight == 3)
    }

    @Test("断网后重试那一片，然后接着传")
    func retriesAfterTheNetworkDrops() async throws {
        let dropped = Flag(true)
        let server = FakeUploadServer(
            size: 25,
            beforePut: { index, _ in if index == 1, dropped.take() { throw networkDown } })

        let done = try await uploader(server, concurrency: 1, retryDelays: [.zero, .zero]).upload(MemoryVideo(size: 25))

        #expect(done.complete)
        #expect(await server.received.count == 3)
        #expect(await server.putCalls == 4)
    }

    @Test("服务器自己出了错也重试")
    func retriesWhenTheServerFails() async throws {
        let failing = Flag(true)
        let server = FakeUploadServer(
            size: 10,
            beforePut: { _, _ in
                if failing.take() { throw ApiError(status: 502, message: "服务暂时不可用（HTTP 502）") }
            })

        let done = try await uploader(server, retryDelays: [.zero]).upload(MemoryVideo(size: 10))

        #expect(done.complete)
    }

    @Test("重试用完就放弃，带上最后一次的错误")
    func givesUpOnceRetriesAreUsed() async {
        let server = FakeUploadServer(size: 25, beforePut: { _, _ in throw networkDown })

        let error = await #expect(throws: ApiError.self) {
            _ = try await uploader(server, concurrency: 1, retryDelays: [.zero, .zero]).upload(MemoryVideo(size: 25))
        }

        #expect(error?.message == "网络连接失败，请检查网络后重试")
        #expect(await server.putCalls == 3)
    }

    @Test("服务器说这一片不对就不重试：重试多少次结果都一样")
    func doesNotRetryWhenTheChunkIsWrong() async {
        let server = FakeUploadServer(
            size: 25, beforePut: { _, _ in throw ApiError(status: 400, message: "第 1 片的大小不对（应为 10 字节）") })

        let error = await #expect(throws: ApiError.self) {
            _ = try await uploader(server, concurrency: 1, retryDelays: [.zero, .zero]).upload(MemoryVideo(size: 25))
        }

        #expect(error?.status == 400)
        #expect(await server.putCalls == 1)
    }

    @Test("断网、超时、限流与服务器的 5xx 值得重试，别的 4xx 不值得")
    func decidesWhichFailuresAreWorthRetrying() {
        for status in [0, 408, 429, 500, 502, 503, 507] {
            #expect(VideoUploader.isRetryable(ApiError(status: status, message: "x")), "状态 \(status)")
        }
        for status in [400, 401, 403, 404, 413] {
            #expect(!VideoUploader.isRetryable(ApiError(status: status, message: "x")), "状态 \(status)")
        }
        #expect(!VideoUploader.isRetryable(CancellationError()))
    }

    @Test("调用方一放弃就不再发分片")
    func stopsSendingWhenTheCallerGivesUp() async {
        let box = TaskBox<WeizhangUploadSession, any Error>()
        let server = FakeUploadServer(
            size: 100,
            beforePut: { index, _ in if index == 1 { await box.cancel() } })
        let upload = uploader(server, concurrency: 1)
        let task = Task { try await upload.upload(MemoryVideo(size: 100)) }
        await box.set(task)

        await #expect(throws: CancellationError.self) { try await task.value }

        #expect(await server.putCalls <= 3)
    }

    @Test("放弃时在途的请求常以别的错误收场，调用方看到的仍是它自己的取消")
    func reportsTheCancellationNotItsSideEffects() async {
        let box = TaskBox<WeizhangUploadSession, any Error>()
        let server = FakeUploadServer(
            size: 100,
            beforePut: { index, _ in
                guard index == 1 else { return }
                await box.cancel()
                // 请求被取消时，网络层报的是「网络不通」之类的错，不是 CancellationError。
                throw networkDown
            })
        let upload = uploader(server, concurrency: 1)
        let task = Task { try await upload.upload(MemoryVideo(size: 100)) }
        await box.set(task)

        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test("并发的分片报上来的次序错开了，进度也只往前走，同一个数不报两次")
    func reportsProgressOnlyForward() async {
        let seen = Recorder<WeizhangUploadProgress>()
        let relay = ProgressRelay(total: 30, sink: progress(seen))

        await relay.report(10)
        await relay.report(30)
        await relay.report(20)
        await relay.report(30)

        #expect(await seen.items.map(\.sent) == [10, 30])
    }

    @Test("一片彻底失败时，叫停其余还在传的")
    func callsTheOtherChunksOffWhenOneFailsForGood() async {
        let secondStarted = Latch()
        let cancelled = Recorder<Int>()
        let server = FakeUploadServer(
            size: 40,
            beforePut: { index, _ in
                if index == 0 {
                    // 等另一片真的开始传了才失败：否则它可能根本没来得及开始。
                    await secondStarted.wait()
                    throw ApiError(status: 400, message: "第 1 片的大小不对（应为 10 字节）")
                }
                await secondStarted.open()
                do {
                    try await Task.sleep(for: .seconds(60))
                } catch {
                    await cancelled.add(index)
                    throw error
                }
            })

        let error = await #expect(throws: ApiError.self) {
            _ = try await uploader(server, concurrency: 2).upload(MemoryVideo(size: 40))
        }

        #expect(error?.status == 400)
        #expect(await cancelled.items == [1])
        #expect(await server.putCalls == 2)
    }

    @Test("调用方在重试前的等待里放弃：立刻结束，不等完", .timeLimit(.minutes(1)))
    func stopsWaitingToRetryWhenTheCallerGivesUp() async {
        let failed = Latch()
        let server = FakeUploadServer(
            size: 10,
            beforePut: { _, _ in
                await failed.open()
                throw networkDown
            })
        // 重试前要等一分钟：放弃之后必须立刻结束，而不是等完。
        let upload = VideoUploader(api: server, retryDelays: [.seconds(60)])
        let task = Task { try await upload.upload(MemoryVideo(size: 10)) }
        await failed.wait()
        let started = ContinuousClock.now

        task.cancel()

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(ContinuousClock.now - started < .seconds(10))
        #expect(await server.putCalls == 1)
    }

    @Test("调用方已经放弃时根本不开始")
    func doesNotStartWhenAlreadyGivenUp() async {
        let server = FakeUploadServer(size: 100)
        let gate = Latch()
        let upload = uploader(server)
        let task = Task {
            await gate.wait()
            return try await upload.upload(MemoryVideo(size: 100))
        }
        task.cancel()
        await gate.open()

        await #expect(throws: CancellationError.self) { try await task.value }

        #expect(await server.created.isEmpty)
    }

    @Test("最后一次回答是在更慢的分片落地之前给的，就再问服务器一次")
    func asksTheServerAgain() async throws {
        let server = FakeUploadServer(size: 20, answers: .onlyTheChunkJustSent)

        let done = try await uploader(server, concurrency: 2).upload(MemoryVideo(size: 20))

        #expect(done.complete)
        #expect(await server.checks >= 1)
    }

    @Test("补了几轮服务器还说缺分片，就说视频没传完整")
    func reportsAnIncompleteUpload() async {
        let server = FakeUploadServer(size: 20, answers: .forgetful)

        let error = await #expect(throws: VideoUploadIncomplete.self) {
            _ = try await uploader(server).upload(MemoryVideo(size: 20))
        }

        #expect(error?.userMessage == WeizhangMessages.uploadIncomplete)
        // 每一轮把缺的两片再传一遍，一共补三轮。
        #expect(await server.putCalls == 6)
    }
}
