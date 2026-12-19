import Foundation
import OneBoxCore
import Testing

@testable import ToolWeizhang

/// 这些用例对应 Web `useReportEditor.test.ts` 里「选视频」「放弃视频」「离开页面」三组：
/// 选好视频马上同时上传与识别；放弃时请服务器把已经收到的分片删掉，但不能让迟到的会话编号或删除请求误伤新的上传。
@MainActor
struct VideoIntakeModelTests {
    // MARK: 选视频

    @Test("选好视频就同时开始上传与识别，识别出的内容交给表单")
    func choosingStartsUploadingAndRecognizing() async throws {
        let rig = IntakeRig()

        let video = try await rig.chooseAndSettle()

        #expect(rig.model.video?.name == "DRIVE0001.MP4")
        #expect(rig.model.hasVideo)
        #expect(await rig.grabber.calls == [video.url])
        #expect(rig.model.frameResult == sampleFrameResult())
        #expect(rig.model.recognition == .init(phase: .done, message: "已识别时间和位置，请核对"))
        #expect(rig.model.upload.phase == .done)
        #expect(rig.model.upload.sessionID == rig.server.id)
        #expect(rig.recognized == [sampleFrameResult()])
        // 交给 OCR 的就是取出来的那一帧。
        #expect(await rig.recognizer.frames == [sampleFrame().jpeg])
    }

    @Test("识别读完之前没有读数，读完才有")
    func showsNoReadingUntilTheAnswerArrives() async throws {
        let door = Latch()
        let rig = IntakeRig(recognizer: ScriptedRecognizer([.gated(door, sampleFrameResult())]))

        rig.model.choose(try rig.pick())

        #expect(await eventually { await rig.recognizer.calls == 1 })
        #expect(rig.model.recognition.phase == .working)
        #expect(rig.model.frameResult == nil)
        await door.open()
        await rig.model.waitForRecognition()
        #expect(rig.model.frameResult != nil)
    }

    @Test("重新识别时先不显示读数，换掉或放弃视频之后也不显示")
    func showsNoReadingWhileReadingAgainOrAfterDiscard() async throws {
        let door = Latch()
        let rig = IntakeRig()
        try await rig.chooseAndSettle()
        #expect(rig.model.frameResult != nil)

        await rig.recognizer.script([.gated(door, sampleFrameResult(time: "", hasGPS: false, timeText: "乱七八糟"))])
        rig.model.retryRecognition()
        #expect(rig.model.frameResult == nil)

        await door.open()
        await rig.model.waitForRecognition()
        #expect(rig.model.frameResult?.timeText == "乱七八糟")

        rig.model.discard()
        #expect(rig.model.frameResult == nil)
    }

    @Test("在当前进度重新识别：用给定的画面，不再取首帧")
    func recognizingAGivenFrameUsesItDirectly() async throws {
        let rig = IntakeRig()
        try await rig.chooseAndSettle()
        let firstFrameCalls = await rig.grabber.calls.count
        let current = CapturedFrame(jpeg: Data("current".utf8), time: 12.5, width: 3840, height: 2160)
        let next = sampleFrameResult(time: "2026-12-06 08:11:35")
        await rig.recognizer.script([.result(next)])

        rig.model.recognizeFrame(jpeg: current.jpeg)
        #expect(rig.model.recognition.phase == .working)
        #expect(rig.model.frameResult == nil)
        await rig.model.waitForRecognition()

        #expect(await rig.grabber.calls.count == firstFrameCalls)
        #expect(await rig.recognizer.frames.last == current.jpeg)
        #expect(rig.model.frameResult == next)
        #expect(rig.recognized.last == next)
        #expect(rig.model.recognition == .init(phase: .done, message: "已识别时间和位置，请核对"))
    }

    @Test("画面读不出来时没有读数，上传不受牵连，可以重试")
    func keepsGoingWhenTheFrameCannotBeRead() async throws {
        let unreadable = FrameError(WeizhangMessages.videoUnreadable)
        let rig = IntakeRig(grabber: ScriptedGrabber([.failure(unreadable), .frame(sampleFrame())]))

        try await rig.chooseAndSettle()

        #expect(rig.model.frameResult == nil)
        #expect(rig.model.recognition == .init(phase: .failed, message: WeizhangMessages.videoUnreadable))
        #expect(rig.model.upload.phase == .done)

        rig.model.retryRecognition()
        await rig.model.waitForRecognition()
        #expect(rig.model.recognition.phase == .done)
    }

    @Test(
        "说明没读出什么，用户才知道该填什么",
        arguments: [
            (sampleFrameResult(), "已识别时间和位置，请核对"),
            (sampleFrameResult(hasGPS: false), "已识别时间，没有识别出位置，可在地图上点选"),
            (sampleFrameResult(time: ""), "已识别位置，没有识别出时间，请手动填写"),
            (sampleFrameResult(time: "", hasGPS: false), "没有识别出时间和位置，请手动填写，也可在地图上点选"),
        ])
    func saysWhatItCouldNotRead(result: WeizhangFrameResult, message: String) async throws {
        let rig = IntakeRig(recognizer: ScriptedRecognizer([.result(result)]))

        try await rig.chooseAndSettle()

        #expect(rig.model.recognition == .init(phase: .done, message: message))
        #expect(rig.recognized == [result])
    }

    @Test("识别服务失败时说它自己的解释，别的错误只说一句兜底的话")
    func showsTheServiceExplanationOrAPlainOne() async throws {
        let rig = IntakeRig(
            recognizer: ScriptedRecognizer([.failure(ApiError(status: 502, message: "识别服务暂时不可用"))]))
        try await rig.chooseAndSettle()
        #expect(rig.model.recognition == .init(phase: .failed, message: "识别服务暂时不可用"))

        await rig.recognizer.script([.failure(Boom())])
        try await rig.chooseAndSettle()
        #expect(rig.model.recognition == .init(phase: .failed, message: WeizhangMessages.recognitionFailed))
        #expect(rig.recognized.isEmpty)
    }

    @Test("用户已经换了视频，旧视频迟到的识别结果不算")
    func ignoresTheAnswerForAReplacedVideo() async throws {
        let door = Latch()
        let newer = sampleFrameResult(time: "2026-12-07 08:00:00")
        let rig = IntakeRig(
            recognizer: ScriptedRecognizer([.gated(door, sampleFrameResult()), .result(newer)]))

        rig.model.choose(try rig.pick())
        #expect(await eventually { await rig.recognizer.calls == 1 })
        try await rig.chooseAndSettle()
        await door.open()
        await settle()

        #expect(rig.model.frameResult == newer)
        #expect(rig.recognized == [newer])
    }

    @Test("用户已经换了视频，旧视频迟到的画面也不算")
    func ignoresTheFrameOfAReplacedVideo() async throws {
        let door = Latch()
        let older = sampleFrame(time: 0.5)
        let newer = sampleFrame(time: 0)
        let rig = IntakeRig(grabber: ScriptedGrabber([.gated(door, older), .frame(newer)]))

        rig.model.choose(try rig.pick())
        #expect(await eventually { await rig.grabber.calls.count == 1 })
        try await rig.chooseAndSettle()
        await door.open()
        await settle()

        // 迟到的旧画面没有被送去识别：只有新视频的那一帧去了服务器。
        #expect(await rig.recognizer.frames == [newer.jpeg])
        #expect(await rig.recognizer.calls == 1)
    }

    @Test("用户已经换了视频，旧视频迟到的识别失败也不算")
    func ignoresTheFailureOfAReplacedVideo() async throws {
        let door = Latch()
        let rig = IntakeRig(
            recognizer: ScriptedRecognizer([
                .gatedFailure(door, ApiError(status: 502, message: "识别服务暂时不可用")), .result(sampleFrameResult()),
            ]))

        rig.model.choose(try rig.pick())
        #expect(await eventually { await rig.recognizer.calls == 1 })
        try await rig.chooseAndSettle()
        await door.open()
        await settle()

        #expect(rig.model.recognition == .init(phase: .done, message: "已识别时间和位置，请核对"))
    }

    @Test("还在传、还在识别的时候点重试没有用：不另起一条")
    func retryDoesNothingWhileWorking() async throws {
        let door = Latch()
        let server = FakeUploadServer(size: 1000, chunkSize: 100, beforePut: { _, _ in await door.wait() })
        let rig = IntakeRig(server: server, recognizer: ScriptedRecognizer([.gated(door, sampleFrameResult())]))
        rig.model.choose(try rig.pick())
        #expect(await eventually { await server.putCalls == 1 })
        #expect(await eventually { await rig.recognizer.calls == 1 })

        rig.model.retryUpload()
        rig.model.retryRecognition()
        rig.model.recognizeFrame(jpeg: Data("current".utf8))
        await settle()

        #expect(await server.created.count == 1)
        #expect(await rig.recognizer.calls == 1)
        await door.open()
        await rig.model.waitForUpload()
        await rig.model.waitForRecognition()
        #expect(rig.model.upload.phase == .done)
    }

    @Test("比服务器肯收的大就拒绝，并说明")
    func refusesAVideoBiggerThanTheServerTakes() async throws {
        let rig = IntakeRig(maxVideoBytes: 500)
        let video = try rig.pick(size: 1000)

        rig.model.choose(video)

        #expect(rig.model.video == nil)
        #expect(await rig.server.created.isEmpty)
        #expect(toastMessages(rig.toasts, .error).contains { $0.contains("太大了") })
        // 拒绝了的视频不必留在临时目录里。
        #expect(!FileManager.default.fileExists(atPath: video.url.path))
    }

    @Test("上限按 GB 说出来")
    func saysTheLimitInGigabytes() {
        let rig = IntakeRig(maxVideoBytes: 2_147_483_648)

        #expect(!rig.model.admit(size: 2_147_483_649))
        #expect(toastMessages(rig.toasts, .error) == ["视频太大了，最大 2 GB"])
        #expect(rig.model.admit(size: 2_147_483_648))
    }

    @Test("还没拿到上限时不检查")
    func doesNotCheckBeforeTheLimitIsKnown() {
        let rig = IntakeRig(maxVideoBytes: nil)

        #expect(rig.model.admit(size: Int64.max))
    }

    @Test("上传的进度、失败的原因，重试之后恢复")
    func reportsProgressAndWhyAnUploadFailed() async throws {
        let failing = Flag(true)
        let server = FakeUploadServer(
            size: 1000, chunkSize: 100,
            beforePut: { index, _ in
                if index == 3, failing.take() { throw ApiError(status: 507, message: "服务器的磁盘空间不足") }
            })
        let rig = IntakeRig(server: server)

        try await rig.chooseAndSettle()

        #expect(rig.model.upload.phase == .failed)
        #expect(rig.model.upload.sent == 300)
        #expect(rig.model.upload.total == 1000)
        #expect(rig.model.upload.percent == 30)
        #expect(rig.model.upload.error == "服务器的磁盘空间不足")

        rig.model.retryUpload()
        await rig.model.waitForUpload()
        #expect(rig.model.upload.phase == .done)
        #expect(rig.model.upload.error.isEmpty)
        // 重试接着传：服务器已经有的前三片不再传。
        #expect(await rig.server.puts.map(\.index) == Array(0...9))
    }

    @Test("没传完时百分比向下取整，不写 100")
    func percentRoundsDown() {
        var state = VideoIntakeModel.UploadState(phase: .working, sent: 999, total: 1000)
        #expect(state.percent == 99)
        state.sent = 1000
        #expect(state.percent == 100)
        #expect(VideoIntakeModel.UploadState().percent == 0)
    }

    @Test("换了另一段视频就重新开始，旧视频的临时文件清掉")
    func startsAfreshWhenAnotherVideoReplacesIt() async throws {
        let rig = IntakeRig()
        let first = try await rig.chooseAndSettle()
        #expect(FileManager.default.fileExists(atPath: first.url.path))

        let second = try rig.pick(name: "DRIVE0002.MP4")
        rig.model.choose(second)

        #expect(rig.model.video == second)
        #expect(rig.model.upload.phase == .working)
        #expect(rig.model.recognition.phase == .working)
        #expect(!FileManager.default.fileExists(atPath: first.url.path))
        await rig.model.waitForUpload()
        await rig.model.waitForRecognition()
    }

    // MARK: 放弃

    @Test("放弃时请服务器把视频也删掉，不让它留在硬盘上")
    func givingUpDropsTheVideoFromTheServer() async throws {
        let rig = IntakeRig()
        let video = try await rig.chooseAndSettle()

        rig.model.giveUp()
        await rig.model.waitForRemoval()

        #expect(await rig.server.deleted == [rig.server.id])
        #expect(rig.model.video == nil)
        #expect(rig.model.upload.phase == .idle)
        #expect(rig.model.recognition.phase == .idle)
        #expect(!FileManager.default.fileExists(atPath: video.url.path))
    }

    @Test("传到一半放弃，靠上传在发分片之前就报出来的会话编号删掉它")
    func dropsAHalfSentVideoBySessionNamedBeforeSending() async throws {
        let server = FakeUploadServer(
            size: 1000, chunkSize: 100, beforePut: { _, _ in try await Task.sleep(for: .seconds(3600)) })
        let rig = IntakeRig(server: server)
        rig.model.choose(try rig.pick())
        #expect(await eventually { rig.model.upload.sessionID == server.id })

        rig.model.giveUp()
        await rig.model.waitForRemoval()

        #expect(await server.deleted == [server.id])
    }

    @Test("服务器还没建会话时没有什么可删的")
    func hasNothingToDropBeforeTheServerMadeASession() async throws {
        let server = FakeUploadServer(
            size: 1000, chunkSize: 100, beforeCreate: { try await Task.sleep(for: .seconds(3600)) })
        let rig = IntakeRig(server: server)
        rig.model.choose(try rig.pick())
        #expect(await eventually { await server.created.count == 1 })

        rig.model.giveUp()
        await rig.model.waitForRemoval()

        #expect(await server.deleted.isEmpty)
    }

    @Test("放弃之后才到的会话编号不算：它可能已经属于同一个文件的新上传")
    func ignoresASessionNameThatArrivesAfterGivingUp() async throws {
        let door = Latch()
        let server = FakeUploadServer(size: 1000, chunkSize: 100, beforeCreate: { await door.wait() })
        let rig = IntakeRig(server: server)
        rig.model.choose(try rig.pick())
        #expect(await eventually { await server.created.count == 1 })
        rig.model.giveUp()

        await door.open()
        await settle()
        rig.model.giveUp()
        await rig.model.waitForRemoval()

        #expect(rig.model.upload.sessionID.isEmpty)
        #expect(await server.deleted.isEmpty)
        // 迟到的会话也不会再发分片：上传已经被叫停。
        #expect(await server.putCalls == 0)
    }

    @Test("放弃之后才到的上传进度不算：它可能已经属于新的上传")
    func ignoresProgressThatArrivesAfterGivingUp() async throws {
        let started = Latch()
        let door = Latch()
        let server = FakeUploadServer(
            size: 1000, chunkSize: 100,
            beforePut: { _, _ in
                await started.open()
                await door.wait()
            })
        let rig = IntakeRig(server: server)
        rig.model.choose(try rig.pick())
        await started.wait()
        rig.model.giveUp()

        await door.open()
        #expect(await eventually { await server.puts.count == 1 })
        await settle()

        #expect(rig.model.upload == VideoIntakeModel.UploadState())
    }

    @Test("放弃之后才到的上传失败不算：不能把新的状态写成失败")
    func ignoresAFailureThatArrivesAfterGivingUp() async throws {
        let door = Latch()
        let server = FakeUploadServer(
            size: 1000, chunkSize: 100,
            beforeCreate: {
                await door.wait()
                throw networkDown
            })
        let rig = IntakeRig(server: server)
        rig.model.choose(try rig.pick())
        #expect(await eventually { await server.created.count == 1 })
        rig.model.giveUp()

        await door.open()
        await settle()

        #expect(rig.model.upload == VideoIntakeModel.UploadState())
    }

    @Test("放弃就叫停还在传的分片，不让它在后台白传")
    func givingUpStopsTheChunksInFlight() async throws {
        let started = Latch()
        let cancelled = Recorder<Int>()
        let server = FakeUploadServer(
            size: 1000, chunkSize: 100,
            beforePut: { index, _ in
                await started.open()
                do {
                    try await Task.sleep(for: .seconds(3600))
                } catch {
                    await cancelled.add(index)
                    throw error
                }
            })
        let rig = IntakeRig(server: server)
        rig.model.choose(try rig.pick())
        await started.wait()

        rig.model.giveUp()

        #expect(await eventually { await cancelled.items == [0] })
    }

    @Test("只是换视频或离开页面，服务器上的那份留着自己过期：再选同一个文件能接上")
    func leavesTheServerCopyWhenOnlyReplacedOrLeft() async throws {
        let rig = IntakeRig()
        // 离开页面等于模型被释放，所以这里自己持有一个单独的模型。
        var model: VideoIntakeModel? = VideoIntakeModel(
            uploadAPI: rig.server, recognizeAPI: rig.recognizer, grabber: rig.grabber,
            uploader: VideoUploader(api: rig.server, concurrency: 1, retryDelays: [], sleep: { _ in }),
            toasts: rig.toasts, tempRoot: rig.root)
        model?.choose(try rig.pick())
        await model?.waitForUpload()
        model?.choose(try rig.pick())
        await model?.waitForUpload()
        await model?.waitForRecognition()
        // 换视频时旧的临时文件已经清掉，只剩现在这一份。
        #expect(rig.storedDirectories == 1)

        model = nil

        #expect(rig.storedDirectories == 0)
        #expect(await rig.server.deleted.isEmpty)
    }

    @Test("删除没落地之前不再发同一个文件：它们是同一个会话")
    func doesNotSendTheSameFileBeforeTheDeletionHasFinished() async throws {
        let door = Latch()
        let server = FakeUploadServer(size: 1000, chunkSize: 100, beforeDelete: { await door.wait() })
        let rig = IntakeRig(server: server)
        try await rig.chooseAndSettle()
        #expect(await server.created.count == 1)

        rig.model.giveUp()
        rig.model.choose(try rig.pick())
        await settle()
        #expect(await server.created.count == 1)
        #expect(rig.model.upload.phase == .working)

        await door.open()
        await rig.model.waitForUpload()
        #expect(await server.created.count == 2)
        #expect(rig.model.upload.phase == .done)
    }

    @Test("删除失败也往下走：服务器会清理没人要的")
    func carriesOnWhenTheDeletionFails() async throws {
        let server = FakeUploadServer(size: 1000, chunkSize: 100, beforeDelete: { throw networkDown })
        let rig = IntakeRig(server: server)
        try await rig.chooseAndSettle()

        rig.model.giveUp()
        try await rig.chooseAndSettle()

        #expect(await server.created.count == 2)
        #expect(rig.model.upload.phase == .done)
    }

    @Test("等删除的时候又放弃了，就不再上传这段视频")
    func doesNotUploadAVideoGivenUpAgainWhileWaiting() async throws {
        let door = Latch()
        let server = FakeUploadServer(size: 1000, chunkSize: 100, beforeDelete: { await door.wait() })
        let rig = IntakeRig(server: server)
        try await rig.chooseAndSettle()

        rig.model.giveUp()
        rig.model.choose(try rig.pick())
        await settle()
        rig.model.giveUp()
        await door.open()
        await rig.model.waitForRemoval()
        await settle()

        #expect(await server.created.count == 1)
        #expect(rig.model.upload.phase == .idle)
    }

    // MARK: 回到前台

    @Test("上传时进了后台，回来发现是断网失败，就自动接着传")
    func resumesAnOfflineFailureWhenForegrounded() async throws {
        let offline = Flag(true)
        let server = FakeUploadServer(
            size: 1000, chunkSize: 100, beforePut: { _, _ in if offline.isOn { throw networkDown } })
        let rig = IntakeRig(server: server)
        try await rig.chooseAndSettle()
        #expect(rig.model.upload.phase == .failed)

        offline.set(false)
        rig.model.foregrounded()
        await rig.model.waitForUpload()

        #expect(rig.model.upload.phase == .done)
    }

    @Test("别的失败回到前台也不自动重试：要用户看过原因再点重试")
    func doesNotResumeOtherFailuresWhenForegrounded() async throws {
        let server = FakeUploadServer(
            size: 1000, chunkSize: 100, beforePut: { _, _ in throw ApiError(status: 400, message: "第 1 片的大小不对") })
        let rig = IntakeRig(server: server)
        try await rig.chooseAndSettle()
        let calls = await server.putCalls

        rig.model.foregrounded()
        await settle()

        #expect(rig.model.upload.phase == .failed)
        #expect(await server.putCalls == calls)
    }

    @Test("没传完整不是断网的失败，回到前台也不自动重试")
    func doesNotResumeAnIncompleteUploadWhenForegrounded() async throws {
        let server = FakeUploadServer(size: 1000, chunkSize: 100, answers: .forgetful)
        let rig = IntakeRig(server: server)
        try await rig.chooseAndSettle()
        #expect(rig.model.upload.phase == .failed)
        #expect(rig.model.upload.error == WeizhangMessages.uploadIncomplete)
        let calls = await server.putCalls

        rig.model.foregrounded()
        await settle()

        #expect(await server.putCalls == calls)
    }

    @Test("没有视频、传完了或正在传的时候回到前台什么也不做")
    func foregroundingDoesNothingOtherwise() async throws {
        let rig = IntakeRig()
        rig.model.foregrounded()
        #expect(rig.model.upload.phase == .idle)

        try await rig.chooseAndSettle()
        rig.model.foregrounded()
        await settle()
        #expect(await rig.server.created.count == 1)
    }

    // MARK: 把选中的视频读进来

    @Test("读进来的视频交给选择流程")
    func importingChoosesTheVideo() async throws {
        let rig = IntakeRig()
        let video = try rig.pick()

        await rig.model.importVideo { video }
        await rig.model.waitForUpload()
        await rig.model.waitForRecognition()

        #expect(rig.model.video == video)
        #expect(!rig.model.isImporting)
    }

    @Test("用户没选（取消了选择）就什么也不做")
    func importingNothingChangesNothing() async {
        let rig = IntakeRig()

        await rig.model.importVideo { nil }

        #expect(rig.model.video == nil)
        #expect(toastMessages(rig.toasts, .error).isEmpty)
        #expect(!rig.model.isImporting)
    }

    @Test("读不进来时说明原因，原来的视频原样留着")
    func importFailureIsReportedAndKeepsTheOldVideo() async throws {
        let rig = IntakeRig()
        try await rig.chooseAndSettle()
        let before = rig.model.video

        await rig.model.importVideo { throw Boom() }

        #expect(toastMessages(rig.toasts, .error) == [WeizhangMessages.importFailed])
        #expect(rig.model.video == before)
        #expect(!rig.model.isImporting)
    }

    @Test("读进来之前不接受第二次选择，读的时候也说明在忙")
    func importingIsExclusive() async throws {
        let door = Latch()
        let rig = IntakeRig()
        let video = try rig.pick()
        let second = Recorder<String>()

        let first = Task {
            await rig.model.importVideo {
                await door.wait()
                return video
            }
        }
        #expect(await eventually { rig.model.isImporting })
        await rig.model.importVideo {
            await second.add("called")
            return nil
        }
        #expect(await second.items.isEmpty)

        await door.open()
        await first.value
        #expect(rig.model.video == video)
        await rig.model.waitForUpload()
        await rig.model.waitForRecognition()
    }

    @Test("读的时候被取消不弹提示")
    func importCancellationIsSilent() async {
        let rig = IntakeRig()

        await rig.model.importVideo { throw CancellationError() }

        #expect(toastMessages(rig.toasts, .error).isEmpty)
        #expect(!rig.model.isImporting)
    }
}
