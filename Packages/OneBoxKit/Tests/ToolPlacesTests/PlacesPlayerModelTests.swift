import AVFoundation
import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolPlaces

/// 播放器：用真的 AVFoundation 读夹具里一段几 KB 的示例视频（`Fixtures/places/sample-video.mp4`，320×180、12 秒）。
/// 画面怎么显示、进度条怎么涂蓝由界面测试看。
@MainActor
struct PlacesPlayerModelTests {
    private func sampleURL() throws -> URL { try Fixture.url("places/sample-video.mp4") }

    /// loaded 造一个播放器并等它读到视频的长度；`autoplay` 默认关，免得测试里的时间自己往前走。
    private func loaded(startAt: Double = 0, autoplay: Bool = false) async throws -> PlacesPlayerModel {
        let model = PlacesPlayerModel(url: try sampleURL(), startAt: startAt, autoplay: autoplay)
        #expect(await eventually { model.ready })
        return model
    }

    @Test("读到长度之前播放与拖动都不起作用，读到之后可用")
    func turnsOnOnceTheLengthIsKnown() async throws {
        let model = PlacesPlayerModel(url: try sampleURL(), autoplay: false)
        #expect(!model.ready)
        model.play()
        model.scrub(to: 5)
        model.move(by: 3)
        #expect(!model.playing)
        #expect(model.current == 0)

        #expect(await eventually { model.ready })
        #expect(abs(model.length - 12) < 0.2)
        #expect(model.failure.isEmpty)
    }

    @Test("从搜索命中的第一段开始：读到长度后先挪到那一秒，不自动播就停在那里")
    func startsAtTheFirstMatch() async throws {
        let model = try await loaded(startAt: 8)
        #expect(model.current == 8)
        #expect(!model.playing)
    }

    @Test("命中段在最后半秒里就从头看：停在结尾什么也看不到")
    func aMatchAtTheVeryEndStartsOver() async throws {
        let model = try await loaded(startAt: 11.8)
        #expect(model.current == 0)
    }

    @Test("autoplay 为真：读到长度就开始播，时间往前走")
    func autoplayStartsPlaying() async throws {
        let model = PlacesPlayerModel(url: try sampleURL(), autoplay: true)
        #expect(await eventually { model.playing })
        #expect(await eventually { model.current > 0.2 })
    }

    @Test("已缓冲时间段换成秒：零长与不合法的略过")
    func bufferedSecondsFromLoadedTimeRanges() {
        let valid = NSValue(
            timeRange: CMTimeRange(
                start: CMTime(seconds: 1, preferredTimescale: 600),
                duration: CMTime(seconds: 3, preferredTimescale: 600)))
        let empty = NSValue(timeRange: CMTimeRange(start: .zero, duration: .zero))
        let invalid = NSValue(timeRange: CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 0)))
        #expect(PlacesPlayerModel.bufferedSeconds(from: [valid, empty, invalid]) == [1...4])
    }

    @Test("播放器把系统报的已缓冲时间段暴露出来")
    func exposesBufferedRanges() async throws {
        let model = try await loaded()
        #expect(await eventually { model.buffered.contains { $0.upperBound > 11 } })
    }

    @Test("拖动进度：超出两头的收回来，松手后位置不变，没在拖时松手什么也不做")
    func scrubClampsAndEnds() async throws {
        let model = try await loaded()
        model.scrub(to: 5)
        #expect(model.current == 5)
        model.scrub(to: 99)
        #expect(model.current == model.length)
        model.scrub(to: -4)
        #expect(model.current == 0)
        model.endScrub()
        #expect(model.current == 0)
        model.endScrub()
        #expect(model.current == 0)
    }

    @Test("拖动不改变播放还是暂停")
    func scrubKeepsThePlayingState() async throws {
        let model = try await loaded()
        model.play()
        model.scrub(to: 6)
        #expect(model.playing)
        model.endScrub()
        #expect(model.playing)
    }

    @Test("读屏调进度：一次挪几秒，收在两头")
    func moveBy() async throws {
        let model = try await loaded()
        model.move(by: 3)
        #expect(model.current == 3)
        model.move(by: 100)
        #expect(model.current == model.length)
        model.move(by: -100)
        #expect(model.current == 0)
    }

    @Test("播放与暂停：点一下播、再点一下停")
    func toggles() async throws {
        let model = try await loaded()
        model.toggle()
        #expect(model.playing)
        model.toggle()
        #expect(!model.playing)
    }

    @Test("暂停时把停下的那一刻记成现在，不等下一次计时")
    func pauseRecordsTheStopMoment() async throws {
        let model = try await loaded()
        model.toggle()
        #expect(await eventually { model.current > 0.2 })
        model.pause()
        #expect(!model.playing)
        // 读两次时间差几毫秒是正常的；要守的是没有停在上一次计时的旧值上（最多差 0.1 秒）。
        let actual = model.player.currentTime().seconds
        #expect(abs(model.current - min(model.length, actual)) < 0.05)
    }

    @Test("播完的通知：停下，进度是满的；再点播放从头开始")
    func finishingThenReplaying() async throws {
        let model = try await loaded()
        model.play()
        NotificationCenter.default.post(
            name: AVPlayerItem.didPlayToEndTimeNotification, object: model.player.currentItem)
        #expect(await eventually { !model.playing })
        #expect(model.current == model.length)
        model.toggle()
        #expect(model.playing)
        #expect(model.current == 0)
    }

    @Test("打不开的文件：给出提示，控件一直不可用")
    func unplayableFile() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("not-a-video.mp4")
        try Data("这不是视频".utf8).write(to: url)

        let model = PlacesPlayerModel(url: url, autoplay: true)
        #expect(await eventually { !model.failure.isEmpty })
        #expect(model.failure == PlacesCopy.videoUnplayable)
        #expect(!model.ready)
        #expect(model.length == 0)
        model.toggle()
        #expect(!model.playing)
    }
}
