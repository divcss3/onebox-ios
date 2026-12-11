import Foundation
import OneBoxCore
import OneBoxDesign

@testable import ToolWeizhang

/// Boom 是「程序自己的错」：不是接口回的失败，也不是写给用户看的话，界面只能退到兜底句。
struct Boom: Error {}

/// ScriptedGrabber 按剧本取帧：每次调用用掉一条，只剩最后一条时一直重复它。
actor ScriptedGrabber: FrameGrabbing {
    enum Outcome: Sendable {
        case frame(CapturedFrame)
        case failure(any Error)
        /// gated 要等门开了才给画面。门口的等待不响应取消：模拟「已经取好、才回到调用方」。
        case gated(Latch, CapturedFrame)
        /// hang 停住不动，直到被取消。
        case hang
    }

    private var outcomes: [Outcome]
    private var captureOutcomes: [Outcome]
    private(set) var calls: [URL] = []
    /// captures 是用户截取的每一次：从哪个文件、取第几秒。
    private(set) var captures: [(url: URL, time: Double)] = []

    init(_ outcomes: [Outcome] = [.frame(sampleFrame())], captures: [Outcome]? = nil) {
        self.outcomes = outcomes
        // 没有另外写剧本时，截取的画面就停在被要的那一刻。
        captureOutcomes = captures ?? []
    }

    func script(_ outcomes: [Outcome]) { self.outcomes = outcomes }

    func scriptCaptures(_ outcomes: [Outcome]) { captureOutcomes = outcomes }

    func firstFrame(of url: URL) async throws -> CapturedFrame {
        calls.append(url)
        let outcome = outcomes.count > 1 ? outcomes.removeFirst() : outcomes[0]
        return try await play(outcome)
    }

    func frame(of url: URL, at time: Double) async throws -> CapturedFrame {
        captures.append((url, time))
        guard !captureOutcomes.isEmpty else { return sampleFrame(time: time) }
        let outcome = captureOutcomes.count > 1 ? captureOutcomes.removeFirst() : captureOutcomes[0]
        return try await play(outcome)
    }

    private func play(_ outcome: Outcome) async throws -> CapturedFrame {
        switch outcome {
        case .frame(let frame): return frame
        case .failure(let error): throw error
        case .gated(let latch, let frame):
            await latch.wait()
            return frame
        case .hang:
            try await Task.sleep(for: .seconds(3600))
            throw CancellationError()
        }
    }
}

/// ScriptedRecognizer 按剧本识别，规则同 `ScriptedGrabber`。
actor ScriptedRecognizer: WeizhangRecognizeAPI {
    enum Outcome: Sendable {
        case result(WeizhangFrameResult)
        case failure(any Error)
        /// gated 要等门开了才给结果。门口的等待不响应取消：模拟「请求已发出、答复迟到」。
        case gated(Latch, WeizhangFrameResult)
        /// gatedFailure 要等门开了才失败，门口同样不响应取消。
        case gatedFailure(Latch, any Error)
        case hang
    }

    /// PlateOutcome 是识别一张车牌图的剧本，规则同 `Outcome`。
    enum PlateOutcome: Sendable {
        case result(WeizhangPlateResult)
        case failure(any Error)
        case gated(Latch, WeizhangPlateResult)
    }

    private var outcomes: [Outcome]
    private var plateOutcomes: [PlateOutcome] = []
    private(set) var calls = 0
    private(set) var frames: [Data] = []
    /// plateImages 是交来识别车牌的每一张图（内容与类型）。
    private(set) var plateImages: [(image: Data, contentType: String)] = []

    init(_ outcomes: [Outcome] = [.result(sampleFrameResult())]) { self.outcomes = outcomes }

    func script(_ outcomes: [Outcome]) { self.outcomes = outcomes }

    func scriptPlates(_ outcomes: [PlateOutcome]) { plateOutcomes = outcomes }

    func recognizeFrame(jpeg: Data) async throws -> WeizhangFrameResult {
        calls += 1
        frames.append(jpeg)
        let outcome = outcomes.count > 1 ? outcomes.removeFirst() : outcomes[0]
        switch outcome {
        case .result(let result): return result
        case .failure(let error): throw error
        case .gated(let latch, let result):
            await latch.wait()
            return result
        case .gatedFailure(let latch, let error):
            await latch.wait()
            throw error
        case .hang:
            try await Task.sleep(for: .seconds(3600))
            throw CancellationError()
        }
    }

    func recognizePlate(image: Data, contentType: String) async throws -> WeizhangPlateResult {
        plateImages.append((image, contentType))
        guard !plateOutcomes.isEmpty else { throw Boom() }
        let outcome = plateOutcomes.count > 1 ? plateOutcomes.removeFirst() : plateOutcomes[0]
        switch outcome {
        case .result(let result): return result
        case .failure(let error): throw error
        case .gated(let latch, let result):
            await latch.wait()
            return result
        }
    }
}

/// IntakeRig 把一个 `VideoIntakeModel` 与它的假服务器、假取帧、假识别、临时目录装在一起。
@MainActor
final class IntakeRig {
    let server: FakeUploadServer
    let grabber: ScriptedGrabber
    let recognizer: ScriptedRecognizer
    let toasts = ToastCenter()
    let root: URL
    let model: VideoIntakeModel
    private(set) var recognized: [WeizhangFrameResult] = []

    /// init 的上传一律单线程、不等待重试：失败的场景要立刻见到结果。
    init(
        server: FakeUploadServer = FakeUploadServer(size: 1000, chunkSize: 100),
        grabber: ScriptedGrabber = ScriptedGrabber(), recognizer: ScriptedRecognizer = ScriptedRecognizer(),
        maxVideoBytes: Int64? = nil
    ) {
        self.server = server
        self.grabber = grabber
        self.recognizer = recognizer
        root = FileManager.default.temporaryDirectory.appendingPathComponent("intake-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        model = VideoIntakeModel(
            uploadAPI: server, recognizeAPI: recognizer, grabber: grabber,
            uploader: VideoUploader(api: server, concurrency: 1, retryDelays: [], sleep: { _ in }), toasts: toasts,
            maxVideoBytes: { maxVideoBytes }, tempRoot: root)
        model.onRecognized = { [weak self] in self?.recognized.append($0) }
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    /// pick 造一段落在临时目录里的假视频：大小与假服务器上的文件一致，名字与修改时间固定，每次选都是「同一个文件」。
    func pick(size: Int = 1000, name: String = "DRIVE0001.MP4") throws -> PickedVideo {
        let scratch = root.appendingPathComponent("scratch-\(UUID().uuidString)")
        try Data(count: size).write(to: scratch)
        let url = try TempVideoStore.adopt(scratch, as: name, move: true, in: root)
        return try PickedVideo(copy: url, name: name, modified: Date(timeIntervalSince1970: 1_700_000_000))
    }

    /// choose 选一段视频并等上传与识别都收场。
    @discardableResult
    func chooseAndSettle(size: Int = 1000) async throws -> PickedVideo {
        let video = try pick(size: size)
        model.choose(video)
        await model.waitForUpload()
        await model.waitForRecognition()
        return video
    }

    /// storedDirectories 是临时目录里还留着的视频目录数。
    var storedDirectories: Int {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.filter { $0.hasPrefix(TempVideoStore.directoryPrefix) }.count
    }
}

/// eventually 每隔几毫秒看一次条件，最多等 `timeout`；比固定睡一会儿稳，也比无限等快。
@MainActor
func eventually(timeout: Duration = .seconds(5), _ condition: @MainActor () async -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while await !condition() {
        if ContinuousClock.now > deadline { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

/// settle 给在途的异步动作一点时间落地，用来证明某件事「没有发生」：等不到的东西没法轮询。
func settle(_ duration: Duration = .milliseconds(60)) async {
    try? await Task.sleep(for: duration)
}
