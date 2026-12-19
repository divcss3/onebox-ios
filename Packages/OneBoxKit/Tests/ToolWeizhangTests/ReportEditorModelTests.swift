import Foundation
import OneBoxCore
import OneBoxDesign
import Testing

@testable import ToolWeizhang

/// 新建举报的表单：用例逐条对应 Web `useReportEditor.test.ts` 里选视频之后的那一半
/// （选视频、上传与首帧识别本身在 `VideoIntakeModelTests`）。接口都是假的，不会提交真实的举报。
@MainActor
struct ReportEditorModelTests {
    // MARK: 选视频

    @Test("读到什么就填什么：违法时间填进表单，位置按行车记录仪的 WGS-84 去查")
    func fillsInTheTimeAndThePositionTheFirstFrameShows() async throws {
        let rig = EditorRig()

        try await rig.chooseAndSettle()

        #expect(rig.model.form.illegalTime == "2026-11-20 10:00:00")
        let calls = await rig.geo.calls
        #expect(calls.count == 1)
        #expect(calls.first?.point == WeizhangLatLng(lat: 22.5431, lng: 114.0579))
        #expect(calls.first?.system == .wgs84)
        #expect(rig.model.place == samplePlace())
        #expect(rig.model.locating == false)
        #expect(rig.intake.recognition.message == "已识别时间和位置，请核对")
        #expect(rig.intake.upload.phase == .done)
        #expect(rig.intake.upload.sessionID == rig.server.id)
    }

    @Test("画面里没有位置就不去查，也不动现有的位置")
    func leavesThePositionAloneWhenTheFrameShowsNone() async throws {
        let rig = EditorRig(
            recognizer: ScriptedRecognizer([.result(sampleFrameResult(time: "2026-11-20 10:00:00", hasGPS: false))]))

        try await rig.chooseAndSettle()

        #expect(await rig.geo.calls.isEmpty)
        #expect(rig.model.place == nil)
        #expect(rig.model.form.illegalTime == "2026-11-20 10:00:00")
    }

    @Test("读到位置没读到时间：时间留给用户填；什么也没读到：位置也不查")
    func asksForThePositionOnlyWhenTheFrameHasOne() async throws {
        let recognizer = ScriptedRecognizer([
            .result(sampleFrameResult(time: "2026-11-20 10:00:00", hasGPS: false)),
            .result(sampleFrameResult(time: "", hasGPS: true, lat: 22.5, lng: 114.0)),
            .result(sampleFrameResult(time: "", hasGPS: false)),
        ])
        let rig = EditorRig(recognizer: recognizer)

        for _ in 0..<3 { try await rig.chooseAndSettle() }

        // 只有第二次读到了位置，另外两次不去查。
        #expect(await rig.geo.calls.count == 1)
        #expect(rig.model.form.illegalTime.isEmpty)
        #expect(rig.model.place == nil)
    }

    @Test("换一个视频就从头来：车牌、定位地址与截图都回到初始值")
    func startsAfreshWhenAnotherVideoReplacesTheFirstOne() async throws {
        let rig = EditorRig()
        try await rig.chooseAndSettle()
        rig.model.form.carNum = "粤B12345"
        rig.model.form.locateAddr = "广东省深圳市南山区"
        rig.model.addShot(shotFrame(1))

        try await rig.chooseAndSettle()

        #expect(rig.model.form.carNum == ReportEditorModel.defaultPlate)
        #expect(rig.model.form.locateAddr == ReportEditorModel.defaultLocateAddress)
        #expect(rig.model.shots.isEmpty)
    }

    @Test("初始的表单取服务器给的默认违法类型与第一个车牌类型")
    func startsWithTheServersDefaults() async throws {
        let rig = EditorRig()
        try await rig.chooseAndSettle()

        #expect(rig.model.form.reportType == 8)
        #expect(rig.model.form.carType == "01")
        #expect(rig.model.form.carNum == "粤B")
        #expect(rig.model.form.locateAddr == "广东省深圳市")
        #expect(rig.model.form.illegalAddr.isEmpty)
        #expect(rig.model.form.description.isEmpty)
    }

    @Test("放弃视频，表单、位置、截图和起止点都清掉")
    func forgetsEverythingWhenTheVideoIsGivenUp() async throws {
        let rig = EditorRig()
        try await rig.chooseAndSettle()
        rig.model.form.description = "写了一半"
        rig.model.addShot(shotFrame(1))
        rig.model.setDuration(30)
        // 还有几项没填，保存不了，但「点过保存」记下了。
        await rig.model.save()
        #expect(rig.model.attempted)
        #expect(rig.model.place != nil)

        rig.intake.giveUp()

        #expect(rig.model.form == ReportEditorModel.blankForm(meta: rig.box.value))
        #expect(rig.model.place == nil)
        #expect(rig.model.shots.isEmpty)
        #expect(rig.model.clip == ReportClip())
        #expect(rig.model.duration == 0)
        #expect(rig.model.attempted == false)
        #expect(rig.model.visibleErrors.isEmpty)
    }

    // MARK: 位置

    @Test("点哪里就换到哪里：点的是地图上的火星坐标")
    func movesToThePointTheUserTaps() async {
        let clicked = samplePlace(address: "另一个地方")
        let rig = EditorRig(geo: ScriptedGeo([.place(clicked)]))

        await rig.model.pick(WeizhangLatLng(lat: 22.54, lng: 114.06))

        let calls = await rig.geo.calls
        #expect(calls.first?.point == WeizhangLatLng(lat: 22.54, lng: 114.06))
        #expect(calls.first?.system == .gcj02)
        #expect(rig.model.place == clicked)
        #expect(rig.model.locating == false)
    }

    @Test("定位地址从城市起头，由用户自己改；地图不管查到什么都不动它")
    func leavesTheLocatingAddressToTheUser() async {
        let rig = EditorRig(
            geo: ScriptedGeo([
                .place(samplePlace(address: "另一个地方")),
                .place(samplePlace(address: "第三个地方")),
                .place(samplePlace(address: "", addressError: "腾讯地图没有这个位置的地址描述")),
            ]))
        #expect(rig.model.form.locateAddr == "广东省深圳市")

        await rig.model.pick(WeizhangLatLng(lat: 22.54, lng: 114.06))
        #expect(rig.model.form.locateAddr == "广东省深圳市")

        rig.model.form.locateAddr = "我自己写的地址"
        await rig.model.pick(WeizhangLatLng(lat: 22.55, lng: 114.07))
        await rig.model.pick(WeizhangLatLng(lat: 22.56, lng: 114.08))

        #expect(rig.model.form.locateAddr == "我自己写的地址")
        #expect(rig.model.place?.addressError != nil)
    }

    @Test("查不到时保留原来的位置并说明原因；不是接口给的失败就用兜底的话")
    func keepsTheOldPositionAndTellsTheUserWhenTheLookupFails() async {
        let rig = EditorRig(geo: ScriptedGeo([.place(samplePlace()), .failure(networkDown), .failure(Boom())]))
        await rig.model.pick(WeizhangLatLng(lat: 22.5, lng: 114))

        await rig.model.pick(WeizhangLatLng(lat: 22.6, lng: 114.1))
        await rig.model.pick(WeizhangLatLng(lat: 22.7, lng: 114.2))

        #expect(rig.model.place == samplePlace())
        #expect(rig.model.locating == false)
        #expect(toastMessages(rig.toasts, .error) == ["网络连接失败，请检查网络后重试", "定位失败，请重试"])
    }

    @Test("答复先后颠倒时，以最后点的那一次为准")
    func goesWithTheLastTapWhenAnswersArriveOutOfOrder() async {
        let door = Latch()
        let rig = EditorRig(
            geo: ScriptedGeo([
                .gated(door, samplePlace(address: "第一次点的")), .place(samplePlace(address: "第二次点的")),
            ]))

        let first = Task { await rig.model.pick(WeizhangLatLng(lat: 22.5, lng: 114)) }
        #expect(await eventually { await rig.geo.calls.count == 1 })
        await rig.model.pick(WeizhangLatLng(lat: 22.6, lng: 114.1))
        await door.open()
        await first.value

        #expect(rig.model.place?.address == "第二次点的")
        #expect(rig.model.locating == false)
    }

    @Test("视频已经放弃了，迟到的定位结果不算，也不提示")
    func ignoresALookupForAVideoThatWasDropped() async throws {
        let door = Latch()
        let rig = EditorRig(geo: ScriptedGeo([.gated(door, samplePlace())]))
        // 识别带来的那次定位停在门口。
        try await rig.intakeRig.chooseAndSettle()
        #expect(await eventually { await rig.geo.calls.count == 1 })
        #expect(rig.model.locating)

        rig.intake.giveUp()
        await door.open()
        await settle()

        #expect(rig.model.place == nil)
        #expect(rig.model.locating == false)
        #expect(toastMessages(rig.toasts, .error).isEmpty)
    }

    // MARK: 截图与起止点

    @Test("截图只收上游要的张数，多了不收")
    func keepsAsManyShotsAsTheUpstreamWantsAndNoMore() {
        let rig = EditorRig()

        let accepted = [1.0, 2, 3, 4].map { rig.model.addShot(shotFrame($0)) }

        #expect(accepted == [true, true, true, false])
        #expect(rig.model.shots.map(\.time) == [1, 2, 3])
    }

    @Test("按编号删一张截图，没有这个编号就什么也不做")
    func removesAShotById() {
        let rig = EditorRig()
        rig.model.addShot(shotFrame(1))
        rig.model.addShot(shotFrame(2))
        let first = rig.model.shots[0].id

        rig.model.removeShot(id: first)
        rig.model.removeShot(id: 999)

        #expect(rig.model.shots.map(\.time) == [2])
    }

    @Test("删掉再截的那张是新的编号，不会和旧的重名")
    func neverReusesAShotId() {
        let rig = EditorRig()
        rig.model.addShot(shotFrame(1))
        let gone = rig.model.shots[0].id
        rig.model.removeShot(id: gone)

        rig.model.addShot(shotFrame(1))

        #expect(rig.model.shots[0].id != gone)
    }

    @Test("终点默认在视频的末尾，用户另选了终点就不再动它")
    func endsTheClipAtTheEndOfTheVideoUntilTheUserPicksAnotherEnd() {
        let rig = EditorRig()

        rig.model.setDuration(65.4321)
        #expect(rig.model.clip == ReportClip(start: 0, end: 65.43))

        rig.model.clip.end = 20
        rig.model.setDuration(65.4321)
        #expect(rig.model.clip.end == 20)

        // 换了个更短的视频：终点不能留在视频之外。
        rig.model.setDuration(10)
        #expect(rig.model.clip.end == 10)
    }

    @Test("按片段占整段视频的比例估算它有多大")
    func guessesTheSizeOfTheClipFromItsShareOfTheVideo() async throws {
        let rig = EditorRig()
        try await rig.chooseAndSettle(size: 1000)
        #expect(rig.model.clipEstimateBytes == 0)

        rig.model.setDuration(100)
        rig.model.clip.start = 10
        rig.model.clip.end = 30

        #expect(rig.model.clipEstimateBytes == 200)
    }

    @Test("终点不在起点之后、或没有视频，就估不出大小")
    func doesNotGuessASizeItDoesNotHave() async throws {
        let rig = EditorRig()
        #expect(rig.model.clipEstimateBytes == 0)
        try await rig.chooseAndSettle(size: 1000)
        rig.model.setDuration(100)
        rig.model.clip.start = 30
        rig.model.clip.end = 10

        #expect(rig.model.clipEstimateBytes == 0)
    }

    // MARK: 截取当前画面

    @Test("截取：按播放器停的那一刻去取，取到的记进截图")
    func capturesTheFrameAtTheGivenTime() async throws {
        let rig = EditorRig()
        let video = try await rig.intakeRig.chooseAndSettle()

        await rig.model.capture(at: 14.5)

        let captures = await rig.grabber.captures
        #expect(captures.count == 1)
        #expect(captures.first?.url == video.url)
        #expect(captures.first?.time == 14.5)
        #expect(rig.model.shots.map(\.time) == [14.5])
        #expect(rig.model.capturing == false)
    }

    @Test("一帧还没取回来时再点没有用，不会一次点出两张")
    func cannotCaptureTwiceAtOnce() async throws {
        let door = Latch()
        let rig = EditorRig()
        try await rig.intakeRig.chooseAndSettle()
        await rig.grabber.scriptCaptures([.gated(door, shotFrame(5))])

        let first = Task { await rig.model.capture(at: 5) }
        #expect(await eventually { rig.model.capturing })
        await rig.model.capture(at: 6)
        await door.open()
        await first.value

        #expect(await rig.grabber.captures.count == 1)
        #expect(rig.model.shots.map(\.time) == [5])
    }

    @Test("取不到画面时用失败自带的话，别的失败用兜底的话；已有的截图不受影响")
    func saysWhyAFrameCouldNotBeTaken() async throws {
        let rig = EditorRig()
        try await rig.intakeRig.chooseAndSettle()
        rig.model.addShot(shotFrame(1))
        await rig.grabber.scriptCaptures([.failure(FrameError.seekFailed), .failure(Boom())])

        await rig.model.capture(at: 2)
        await rig.model.capture(at: 3)

        #expect(toastMessages(rig.toasts, .error) == ["视频定位失败，请重试", "截图失败，请重试"])
        #expect(rig.model.shots.map(\.time) == [1])
        #expect(rig.model.capturing == false)
    }

    @Test("取帧期间视频换掉了，那一帧不算")
    func dropsAFrameOfAVideoThatWasReplaced() async throws {
        let door = Latch()
        let rig = EditorRig()
        try await rig.intakeRig.chooseAndSettle()
        await rig.grabber.scriptCaptures([.gated(door, shotFrame(5))])
        let pending = Task { await rig.model.capture(at: 5) }
        #expect(await eventually { rig.model.capturing })

        rig.intake.discard()
        await door.open()
        await pending.value

        #expect(rig.model.shots.isEmpty)
    }

    @Test("按当前进度重新识别：用播放器停的那一刻取帧，读到的时间和位置更新表单")
    func recognizesCurrentFrameAtPlaybackProgress() async throws {
        let rig = EditorRig()
        let video = try await rig.chooseAndSettle()
        let firstFrameCalls = await rig.grabber.calls.count
        let next = sampleFrameResult(time: "2026-11-20 10:05:00", lat: 22.6, lng: 114.1)
        await rig.recognizer.script([.result(next)])

        await rig.model.recognizeCurrent(at: 12.5)
        await rig.intake.waitForRecognition()
        await rig.model.waitForLocate()

        #expect(await rig.grabber.calls.count == firstFrameCalls)
        #expect(await rig.grabber.captures.last?.url == video.url)
        #expect(await rig.grabber.captures.last?.time == 12.5)
        #expect(rig.intake.frameResult == next)
        #expect(rig.model.form.illegalTime == "2026-11-20 10:05:00")
        #expect(await rig.geo.calls.last?.point.lat == 22.6)
        #expect(await rig.geo.calls.last?.point.lng == 114.1)
    }

    @Test("取不到当前画面时不发识别请求，并说明原因")
    func saysWhyTheCurrentFrameCouldNotBeTaken() async throws {
        let rig = EditorRig()
        try await rig.chooseAndSettle()
        let callsBefore = await rig.recognizer.calls
        await rig.grabber.scriptCaptures([.failure(FrameError.seekFailed)])

        await rig.model.recognizeCurrent(at: 5)

        #expect(await rig.recognizer.calls == callsBefore)
        #expect(toastMessages(rig.toasts, .error) == ["视频定位失败，请重试"])
    }

    @Test("没有视频、或已经截满，截取就什么也不做")
    func doesNotCaptureWithoutAVideoOrWhenFull() async throws {
        let rig = EditorRig()
        await rig.model.capture(at: 1)
        #expect(await rig.grabber.captures.isEmpty)

        try await rig.intakeRig.chooseAndSettle()
        for time in [1.0, 2, 3] { rig.model.addShot(shotFrame(time)) }
        await rig.model.capture(at: 4)

        #expect(await rig.grabber.captures.isEmpty)
        #expect(rig.model.shots.count == 3)
    }

    // MARK: 车牌

    @Test("从识别的图里取车牌和车牌类型")
    func takesThePlateAndItsTypeFromAPicture() async {
        let rig = EditorRig()
        await rig.recognizer.scriptPlates([.result(plateResult("粤BD12345", type: "02"))])

        await rig.model.recognizePlate(image: Data("png".utf8), contentType: "image/png")

        #expect(rig.model.form.carNum == "粤BD12345")
        #expect(rig.model.form.carType == "02")
        let images = await rig.recognizer.plateImages
        #expect(images.count == 1)
        #expect(images.first?.image == Data("png".utf8))
        #expect(images.first?.contentType == "image/png")
    }

    @Test("识别成功不在车牌框下面再说一遍：填进去的车牌就是答案，读到的内容摆在放大的截图旁边")
    func doesNotAnnounceASuccessUnderThePlateField() async {
        let rig = EditorRig()
        await rig.recognizer.scriptPlates([.result(plateResult())])

        await rig.model.recognizePlate(image: Data(), contentType: "image/png")

        #expect(rig.model.plateNote == ReportEditorModel.PlateNote(phase: .done, message: ""))
    }

    @Test("留着图里读到的内容，让用户拿去和截图对照")
    func keepsWhatThePictureRead() async {
        let rig = EditorRig()
        #expect(rig.model.plateResult == nil)
        await rig.recognizer.scriptPlates([.result(plateResult("粤BD12345", type: "02"))])

        await rig.model.recognizePlate(image: Data(), contentType: "image/png")

        #expect(rig.model.plateResult == plateResult("粤BD12345", type: "02"))
    }

    @Test("图里没有车牌或服务失败时没有读数：旧的读数不能留着冒充新图的")
    func hasNoReadingWhenThePictureShowsNoneOrTheServiceFails() async {
        let rig = EditorRig()
        let read = plateResult("粤B12345", type: "01")
        await rig.recognizer.scriptPlates([
            .result(read), .result(plateResult("", type: "")), .result(read),
            .failure(ApiError(status: 502, message: "识别服务暂时不可用")),
        ])

        await rig.model.recognizePlate(image: Data(), contentType: "image/png")
        #expect(rig.model.plateResult == read)

        await rig.model.recognizePlate(image: Data(), contentType: "image/png")
        #expect(rig.model.plateResult == nil)

        await rig.model.recognizePlate(image: Data(), contentType: "image/png")
        await rig.model.recognizePlate(image: Data(), contentType: "image/png")
        #expect(rig.model.plateResult == nil)
    }

    @Test("识别在途时说在识别，前一张的读数先收起来")
    func saysItIsReadingWhileTheAnswerIsOnItsWay() async {
        let door = Latch()
        let rig = EditorRig()
        await rig.recognizer.scriptPlates([.result(plateResult()), .gated(door, plateResult("粤B22222", type: "01"))])
        await rig.model.recognizePlate(image: Data(), contentType: "image/png")

        let second = Task { await rig.model.recognizePlate(image: Data(), contentType: "image/png") }
        #expect(await eventually { rig.model.plateNote.phase == .working })

        #expect(rig.model.plateNote.message == "正在识别车牌…")
        #expect(rig.model.plateResult == nil)
        await door.open()
        await second.value
        #expect(rig.model.plateResult?.plate == "粤B22222")
    }

    @Test("答复先后颠倒时，以最后选的那张图为准")
    func goesWithTheLastPictureWhenTheAnswersArriveOutOfOrder() async {
        let door = Latch()
        let rig = EditorRig()
        await rig.recognizer.scriptPlates([
            .gated(door, plateResult("粤B11111", type: "02")), .result(plateResult("粤B22222", type: "01")),
        ])

        let first = Task { await rig.model.recognizePlate(image: Data("1".utf8), contentType: "image/png") }
        #expect(await eventually { await rig.recognizer.plateImages.count == 1 })
        await rig.model.recognizePlate(image: Data("2".utf8), contentType: "image/png")
        await door.open()
        await first.value

        #expect(rig.model.form.carNum == "粤B22222")
        #expect(rig.model.plateResult?.plate == "粤B22222")
    }

    @Test("视频放弃之前选的图，迟到的答复不算")
    func ignoresTheAnswerForAPictureChosenBeforeTheVideoWasGivenUp() async throws {
        let door = Latch()
        let rig = EditorRig()
        try await rig.chooseAndSettle()
        await rig.recognizer.scriptPlates([.gated(door, plateResult("粤B12345", type: "01"))])
        let pending = Task { await rig.model.recognizePlate(image: Data(), contentType: "image/png") }
        #expect(await eventually { await rig.recognizer.plateImages.count == 1 })

        rig.intake.giveUp()
        await door.open()
        await pending.value

        #expect(rig.model.plateResult == nil)
        #expect(rig.model.form.carNum == ReportEditorModel.defaultPlate)
        #expect(rig.model.plateNote.phase == .idle)
    }

    @Test("放弃视频，车牌的读数也一并忘掉")
    func forgetsThePlateReadingWhenTheVideoIsGivenUp() async throws {
        let rig = EditorRig()
        try await rig.chooseAndSettle()
        await rig.recognizer.scriptPlates([.result(plateResult("粤B12345", type: "01"))])
        await rig.model.recognizePlate(image: Data(), contentType: "image/png")

        rig.intake.giveUp()

        #expect(rig.model.plateResult == nil)
    }

    @Test("图里没读出车牌类型、或读出的类型服务器不认识，用户选的类型保持不变")
    func keepsTheTypeTheUserChoseWhenThePictureDoesNotTell() async {
        let rig = EditorRig()
        rig.model.form.carType = "02"
        await rig.recognizer.scriptPlates([
            .result(plateResult("粤B12345", type: "")), .result(plateResult("粤B23456", type: "99")),
        ])

        await rig.model.recognizePlate(image: Data(), contentType: "image/png")
        #expect(rig.model.form.carNum == "粤B12345")
        #expect(rig.model.form.carType == "02")

        await rig.model.recognizePlate(image: Data(), contentType: "image/png")
        #expect(rig.model.form.carNum == "粤B23456")
        #expect(rig.model.form.carType == "02")
    }

    @Test("图里没有车牌或服务失败，车牌保持原样，并说明原因")
    func leavesThePlateAloneWhenThereIsNoneInThePictureOrTheServiceFails() async {
        let rig = EditorRig()
        rig.model.form.carNum = "粤B88888"
        await rig.recognizer.scriptPlates([
            .result(plateResult("", type: "")), .failure(ApiError(status: 502, message: "识别服务暂时不可用")),
            .failure(Boom()),
        ])

        await rig.model.recognizePlate(image: Data(), contentType: "image/png")
        #expect(rig.model.form.carNum == "粤B88888")
        #expect(rig.model.plateNote == ReportEditorModel.PlateNote(phase: .failed, message: "没有识别出车牌，请手动填写"))

        await rig.model.recognizePlate(image: Data(), contentType: "image/png")
        #expect(rig.model.form.carNum == "粤B88888")
        #expect(rig.model.plateNote.message == "识别服务暂时不可用")

        await rig.model.recognizePlate(image: Data(), contentType: "image/png")
        #expect(rig.model.plateNote.message == "识别失败，请手动填写")
    }

    // MARK: 校验

    @Test("第一次点保存之前什么错也不亮，点过之后把所有的问题都列出来")
    func showsNothingWrongBeforeTheFirstAttemptThenEverythingThatIs() async {
        let rig = EditorRig()
        #expect(rig.model.visibleErrors.isEmpty)
        #expect(rig.model.problems.isEmpty)

        await rig.model.save()

        // 车牌默认只有「粤B」，不是一个完整的车牌，和别的必填项一样要提示；位置是选填的，不在这里。
        #expect(Set(rig.model.visibleErrors.keys) == [.illegalAddr, .illegalTime, .shots, .video, .clip, .carNum])
        #expect(rig.model.visibleErrors[.shots] == "需要截取 3 张图片（已有 0 张）")
        // 列出来的顺序固定：视频、时间、起止点、截图、车牌、地址、描述。
        #expect(
            rig.model.problems == [
                "请先选择视频", "请填写违法时间", "结束点要在开始点之后", "需要截取 3 张图片（已有 0 张）",
                PlateValidation.errorMessage, "请填写违法地址",
            ])
        #expect(await rig.writer.created.isEmpty)
    }

    @Test("检查违法时间、车牌、描述和起止点")
    func checksTheTimeThePlateTheDescriptionAndTheClip() async throws {
        let rig = EditorRig()
        try await rig.fillIn()
        #expect(rig.model.errors.isEmpty)

        rig.model.form.illegalTime = "2026/11/20 10:00"
        rig.model.form.carNum = "  "
        rig.model.form.description = String(repeating: "字", count: 101)
        rig.model.clip.end = 5

        #expect(
            rig.model.errors == [
                .illegalTime: "时间格式应为 2026-11-20 10:00:00", .carNum: PlateValidation.errorMessage,
                .description: "补充描述最多 100 个字", .clip: "结束点要在开始点之后",
            ])
    }

    @Test("补充描述按字符数：一个表情算一个字，前后的空白不算")
    func countsTheDescriptionInCharacters() async throws {
        let rig = EditorRig()
        try await rig.fillIn()

        rig.model.form.description = " " + String(repeating: "😀", count: 100) + " "
        #expect(rig.model.errors[.description] == nil)
        rig.model.form.description = String(repeating: "😀", count: 101)
        #expect(rig.model.errors[.description] == "补充描述最多 100 个字")
        #expect(ReportEditorModel.runeCount("😀字a") == 3)
    }

    @Test("违法时间一栏是空白时说没填，而不是格式不对")
    func asksForTheTimeBeforeCheckingItsShape() {
        let rig = EditorRig()
        rig.model.form.illegalTime = "   "

        #expect(rig.model.errors[.illegalTime] == "请填写违法时间")
    }

    @Test("保存按钮旁的提示：视频还在传时说传到多少，没传完时叫用户重试，传好了就没有")
    func explainsWhyTheVideoIsNotReady() async throws {
        let door = Latch()
        let server = FakeUploadServer(size: 1000, chunkSize: 100, beforeCreate: { await door.wait() })
        let rig = EditorRig(server: server)
        #expect(rig.model.saveHint.isEmpty)
        rig.intake.choose(try rig.intakeRig.pick())
        await settle()

        #expect(rig.model.saveHint == "视频还在上传（0%），传完才能保存")
        await door.open()
        await rig.intake.waitForUpload()
        #expect(rig.model.saveHint.isEmpty)
        #expect(rig.model.uploadReady)

        let broken = EditorRig(server: FakeUploadServer(size: 1000, chunkSize: 100, beforeCreate: { throw Boom() }))
        broken.intake.choose(try broken.intakeRig.pick())
        await broken.intake.waitForUpload()
        #expect(broken.model.saveHint == "视频没有传完，请先点上面的“重试”")
        #expect(broken.model.uploadReady == false)
    }

    // MARK: 保存

    @Test("保存：详情是一份 JSON，三张截图按截取的顺序跟着走")
    func sendsTheReportAsAFormWithTheDetailsAndTheShots() async throws {
        let rig = EditorRig()
        try await rig.fillIn()

        let report = await rig.model.save()

        #expect(report == sampleReport(id: 7))
        let sent = try #require(await rig.writer.created.first)
        #expect(
            sent.meta
                == WeizhangReportMeta(
                    uploadID: rig.server.id, clipStart: 12.35, clipEnd: 30, carNum: "粤BD12345", carType: "01",
                    reportType: 8, illegalAddr: "深南大道与益田路交叉口", locateAddr: "广东省深圳市", description: "连续变道未打灯",
                    illegalTime: "2026-11-20 10:00:00", lat: 22.5431, lng: 114.0579, shotTimes: [14, 18.5, 22.25]))
        // 三张图的内容各不相同，才分得出顺序。
        #expect(sent.shots == [14.0, 18.5, 22.25].map { shotFrame($0).jpeg })
    }

    @Test("没有识别到位置也没在地图上点选时照样能保存，位置按 0 提交")
    func savesWithoutAPositionWhenNoneWasRecognizedOrPicked() async throws {
        let rig = EditorRig(
            recognizer: ScriptedRecognizer([.result(sampleFrameResult(time: "2026-11-20 10:00:00", hasGPS: false))]))
        try await rig.chooseAndSettle()
        rig.fillRest()
        #expect(rig.model.place == nil)
        #expect(await rig.geo.calls.isEmpty)

        let report = await rig.model.save()

        #expect(report != nil)
        let sent = try #require(await rig.writer.created.first?.meta)
        #expect(sent.lat == 0)
        #expect(sent.lng == 0)
    }

    @Test("提交的是 WGS-84 的位置，不是地图用的那一套")
    func submitsTheWGS84PositionNotTheOneTheMapUses() async throws {
        let rig = EditorRig()
        try await rig.fillIn()

        await rig.model.save()

        let sent = try #require(await rig.writer.created.first?.meta)
        let place = samplePlace()
        #expect(sent.lat == place.wgs84.lat)
        #expect(sent.lng == place.wgs84.lng)
        #expect(sent.lat != place.gcj02.lat)
    }

    @Test("刚用掉的上传，不请服务器删")
    func doesNotAskTheServerToDropTheUploadItHasJustUsedUp() async throws {
        let rig = EditorRig()
        try await rig.fillIn()

        await rig.model.save()
        await rig.intake.waitForRemoval()

        #expect(await rig.server.deleted.isEmpty)
    }

    @Test("保存之后从头来：存下的举报在表单里什么都不留，并说明什么时候自动提交")
    func startsOverAfterSavingAndSaysWhenItWillBeSubmitted() async throws {
        let rig = EditorRig()
        try await rig.fillIn()

        let report = try #require(await rig.model.save())

        #expect(rig.saved == [report])
        #expect(rig.intake.video == nil)
        #expect(rig.model.shots.isEmpty)
        #expect(rig.model.place == nil)
        #expect(rig.model.form.carNum == ReportEditorModel.defaultPlate)
        #expect(rig.model.form.illegalAddr.isEmpty)
        #expect(rig.model.form.locateAddr == ReportEditorModel.defaultLocateAddress)
        #expect(rig.model.form.illegalTime.isEmpty)
        #expect(rig.model.form.description.isEmpty)
        #expect(rig.model.visibleErrors.isEmpty)
        #expect(toastMessages(rig.toasts, .success) == ["已保存，将在 \(Format.dateTime(report.submitAt)) 自动提交"])
    }

    @Test("视频还在传的时候什么也不发；传完了再保存就行")
    func doesNotSendAnythingWhileTheVideoIsStillOnItsWay() async throws {
        let door = Latch()
        let rig = EditorRig(server: FakeUploadServer(size: 1000, chunkSize: 100, beforeCreate: { await door.wait() }))
        rig.intake.choose(try rig.intakeRig.pick())
        await rig.intake.waitForRecognition()
        await rig.model.waitForLocate()
        rig.fillRest()

        #expect(rig.model.uploadReady == false)
        #expect(await rig.model.save() == nil)
        #expect(await rig.writer.created.isEmpty)

        await door.open()
        await rig.intake.waitForUpload()
        #expect(await rig.model.save() != nil)
    }

    @Test("服务器不收这份举报时，用户填的一切都留着，可以改了再存")
    func keepsEverythingTheUserEnteredWhenTheServerTurnsTheReportDown() async throws {
        let rig = EditorRig(writer: ScriptedWriter([.failure(ApiError(status: 400, message: "违法时间已超过 72 小时"))]))
        try await rig.fillIn()

        #expect(await rig.model.save() == nil)

        #expect(rig.model.saving == false)
        #expect(rig.model.shots.count == 3)
        #expect(rig.model.form.illegalAddr == " 深南大道与益田路交叉口 ")
        #expect(rig.intake.video != nil)
        #expect(toastMessages(rig.toasts, .error) == ["违法时间已超过 72 小时"])
    }

    @Test("不是接口给的失败，提示用兜底的话")
    func usesAPlainMessageForAFailureOfItsOwn() async throws {
        let rig = EditorRig(writer: ScriptedWriter([.failure(Boom())]))
        try await rig.fillIn()

        #expect(await rig.model.save() == nil)

        #expect(toastMessages(rig.toasts, .error) == [Messages.fallbackFailure])
    }

    @Test("同一份举报不会同时存两次")
    func doesNotSaveTheSameReportTwiceAtOnce() async throws {
        let door = Latch()
        let rig = EditorRig(writer: ScriptedWriter([.gated(door, sampleReport(id: 7))]))
        try await rig.fillIn()

        let first = Task { await rig.model.save() }
        #expect(await eventually { rig.model.saving })
        #expect(await rig.model.save() == nil)
        await door.open()
        _ = await first.value

        #expect(await rig.writer.created.count == 1)
        #expect(rig.model.saving == false)
    }
}
