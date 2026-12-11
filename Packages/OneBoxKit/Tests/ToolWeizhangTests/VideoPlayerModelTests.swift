import AVFoundation
import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 播放器：用真的 AVFoundation 读一段几 KB 的示例视频（`Fixtures/weizhang/sample-drive.mp4`，320×180、2 秒），
/// 逐条对应 Web `VideoPanel.test.ts` 里播放器那一半。画面怎么显示、按钮怎么排由界面测试看。
@MainActor
struct VideoPlayerModelTests {
    /// Told 记下播放器通知过的长度。
    @MainActor
    final class Told {
        var lengths: [Double] = []
    }

    private func sampleURL() throws -> URL {
        try Fixture.url("weizhang/sample-drive.mp4")
    }

    /// loadedModel 造一个播放器并等它读到视频的长度。
    private func loadedModel() async throws -> VideoPlayerModel {
        let model = VideoPlayerModel(url: try sampleURL())
        #expect(await eventually { model.ready })
        return model
    }

    @Test("读到长度之前所有操作都不可用，读到之后可用，并且只通知一次长度")
    func turnsOnOnceTheLengthIsKnown() async throws {
        let told = Told()
        let model = VideoPlayerModel(url: try sampleURL())
        model.onLength = { told.lengths.append($0) }

        #expect(model.ready == false)
        model.moveTo(1)
        model.toggle()
        #expect(model.current == 0)
        #expect(model.playing == false)

        #expect(await eventually { model.ready })
        #expect(abs(model.length - 2) < 0.1)
        await settle()
        #expect(told.lengths.count == 1)
        #expect(model.failure.isEmpty)
    }

    @Test("不是视频的文件：说打不开并带上系统错误码，控件一直不可用")
    func staysOffForAFileThatIsNotAVideo() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("not-a-video.mp4")
        try Data("这不是视频".utf8).write(to: url)

        let model = VideoPlayerModel(url: url)

        #expect(await eventually { !model.failure.isEmpty })
        #expect(model.failure.hasPrefix(WeizhangMessages.videoUnreadable))
        #expect(model.failure.contains("系统错误码"))
        #expect(model.ready == false)
        #expect(model.length == 0)
        model.toggle()
        #expect(model.playing == false)
    }

    @Test("拖到某一刻：先停下，时间记在拖到的地方，超出两头的收回来")
    func movesToATimeAndNotPastEitherEnd() async throws {
        let model = try await loadedModel()

        model.moveTo(1.25)
        #expect(model.current == 1.25)
        model.moveTo(99)
        #expect(model.current == model.length)
        model.moveTo(-3)
        #expect(model.current == 0)
    }

    @Test("左右微调半秒，到了头就停在头上")
    func nudgesHalfASecondEitherWayAndNotPastEitherEnd() async throws {
        let model = try await loadedModel()
        model.moveTo(1)

        model.nudge(VideoPlayerModel.nudgeSeconds)
        #expect(model.current == 1.5)
        model.nudge(-VideoPlayerModel.nudgeSeconds)
        model.nudge(-VideoPlayerModel.nudgeSeconds)
        model.nudge(-VideoPlayerModel.nudgeSeconds)
        #expect(model.current == 0)
        model.nudge(-VideoPlayerModel.nudgeSeconds)
        #expect(model.current == 0)
        model.moveTo(model.length - 0.2)
        model.nudge(VideoPlayerModel.nudgeSeconds)
        #expect(model.current == model.length)
    }

    @Test("播放与暂停")
    func playsAndPauses() async throws {
        let model = try await loadedModel()

        model.toggle()
        #expect(model.playing)
        model.toggle()
        #expect(model.playing == false)
    }

    @Test("暂停时把停下的那一刻记成现在，不等下一次计时：截图与起止点要落在用户看到的那一帧")
    func recordsTheMomentItStoppedAt() async throws {
        let model = try await loadedModel()
        model.toggle()
        #expect(await eventually { model.current > 0.2 })

        model.pause()

        #expect(model.playing == false)
        // 播放器停下的那一刻与读它的这一刻差几毫秒是正常的；要守的是没有停在上一次计时的旧值上（最多差 0.1 秒）。
        let actual = model.player.currentTime().seconds
        #expect(abs(model.current - min(model.length, actual)) < 0.05)
    }

    @Test("本来就停着时再暂停：不改用户拖到或微调到的那个值")
    func pausingWhileStoppedKeepsTheChosenTime() async throws {
        let model = try await loadedModel()
        model.moveTo(0.5)

        model.pause()

        #expect(model.current == 0.5)
    }

    @Test("播放时拖到某一刻，就停下来，免得画面和时间对不上")
    func stopsPlayingWhenMovedToATime() async throws {
        let model = try await loadedModel()
        model.toggle()
        #expect(model.playing)

        model.moveTo(1)

        #expect(model.playing == false)
        #expect(model.current == 1)
    }

    @Test("播到头就停在最后一帧；再点播放从头开始")
    func stopsAtTheEndAndPlaysAgainFromTheStart() async throws {
        let model = try await loadedModel()
        model.toggle()

        NotificationCenter.default.post(
            name: AVPlayerItem.didPlayToEndTimeNotification, object: model.player.currentItem)

        #expect(await eventually { !model.playing })
        #expect(model.current == model.length)
        model.toggle()
        #expect(model.playing)
        #expect(model.current == 0)
    }

    @Test("别的视频播完的通知，与这个播放器无关")
    func ignoresTheEndOfAnotherVideo() async throws {
        let model = try await loadedModel()
        model.toggle()

        NotificationCenter.default.post(
            name: AVPlayerItem.didPlayToEndTimeNotification, object: AVPlayerItem(url: try sampleURL()))
        await settle()

        #expect(model.playing)
    }
}
