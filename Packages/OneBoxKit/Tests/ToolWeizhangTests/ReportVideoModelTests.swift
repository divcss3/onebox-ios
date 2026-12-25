import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// ScriptedMediaAPI 是按剧本回答的假接口：下载可以停在半路。任何测试都不会向真实的服务器取视频。
@MainActor
final class ScriptedMediaAPI: WeizhangReportMediaAPI {
    var result: Result<Data, ApiError> = .success(Data("clip-bytes".utf8))
    /// hold 为真时下载挂起，直到 `release()`。
    var hold = false
    private(set) var requested: [Int] = []
    private var held: [CheckedContinuation<Void, Never>] = []

    var heldCount: Int { held.count }

    func release() {
        let waiting = held
        held = []
        for continuation in waiting { continuation.resume() }
    }

    func reportVideo(id: Int) async throws -> Data {
        requested.append(id)
        let scripted = result
        if hold {
            await withCheckedContinuation { held.append($0) }
            try Task.checkCancellation()
        }
        return try scripted.get()
    }
}

/// 详情里那段视频的下载与落盘：下好的文件在临时目录里、失败能重试、模型一放手文件就删。
/// 时限是兜底：假接口会让下载挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ReportVideoModelTests {
    /// withTempRoot 给每个测试一个自己的临时目录，测完整个删掉。
    private func withTempRoot<Value>(_ body: (URL) async throws -> Value) async throws -> Value {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "report-video-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        return try await body(root)
    }

    private func entries(in root: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
    }

    @Test("下载好就落在临时目录里：文件名带举报编号，内容就是下载来的字节")
    func storesTheDownloadedClip() async throws {
        try await withTempRoot { root in
            let api = ScriptedMediaAPI()
            let model = ReportVideoModel(reportID: 9, api: api, tempRoot: root)
            #expect(model.phase == .idle, "开场只摆播放按钮，不下载")
            #expect(api.requested.isEmpty, "打开详情不自动下载")
            await model.load()
            guard case .ready(let url) = model.phase else {
                Issue.record("应当下载好了：\(model.phase)")
                return
            }
            #expect(api.requested == [9])
            #expect(url.lastPathComponent == "report-9.mp4")
            let stored = try Data(contentsOf: url)
            #expect(stored == Data("clip-bytes".utf8))
            #expect(
                url.deletingLastPathComponent().deletingLastPathComponent().standardizedFileURL
                    == root.standardizedFileURL)
        }
    }

    @Test("下载失败：写下原因，不留文件；重试之后好了")
    func failsThenRetries() async throws {
        try await withTempRoot { root in
            let api = ScriptedMediaAPI()
            api.result = .failure(ApiError(status: 404, message: "接口不存在"))
            let model = ReportVideoModel(reportID: 9, api: api, tempRoot: root)
            await model.load()
            #expect(model.phase == .failed("接口不存在"))
            #expect(entries(in: root).isEmpty)
            api.result = .success(Data("clip-bytes".utf8))
            await model.retry()
            guard case .ready = model.phase else {
                Issue.record("重试之后应当好了：\(model.phase)")
                return
            }
            #expect(api.requested == [9, 9])
        }
    }

    @Test("已经下好的不再下第二遍")
    func doesNotDownloadTwice() async throws {
        try await withTempRoot { root in
            let api = ScriptedMediaAPI()
            let model = ReportVideoModel(reportID: 9, api: api, tempRoot: root)
            await model.load()
            await model.load()
            #expect(api.requested == [9])
            #expect(entries(in: root).count == 1)
        }
    }

    @Test("模型放手时临时文件跟着删：详情关掉不留下几十 MB")
    func removesTheFileWhenTheModelGoes() async throws {
        try await withTempRoot { root in
            var model: ReportVideoModel? = ReportVideoModel(reportID: 9, api: ScriptedMediaAPI(), tempRoot: root)
            await model?.load()
            #expect(entries(in: root).count == 1)
            model = nil
            #expect(entries(in: root).isEmpty)
        }
    }

    @Test("下载到一半被取消（详情关了）：不报失败，也不留文件")
    func cancelledDownloadLeavesNothing() async throws {
        try await withTempRoot { root in
            let api = ScriptedMediaAPI()
            api.hold = true
            let model = ReportVideoModel(reportID: 9, api: api, tempRoot: root)
            let loading = Task { await model.load() }
            #expect(await eventually { api.heldCount == 1 })
            loading.cancel()
            api.release()
            await loading.value
            #expect(model.phase == .loading)
            #expect(entries(in: root).isEmpty)
        }
    }

    @Test("两次下载叠在一起：迟到的旧一次不写文件、不改状态")
    func staleDownloadIsIgnored() async throws {
        try await withTempRoot { root in
            let api = ScriptedMediaAPI()
            api.hold = true
            let model = ReportVideoModel(reportID: 9, api: api, tempRoot: root)
            let first = Task { await model.load() }
            #expect(await eventually { api.heldCount == 1 })
            api.hold = false
            api.result = .success(Data("newer".utf8))
            await model.load()
            guard case .ready(let url) = model.phase else {
                Issue.record("后一次应当下好了：\(model.phase)")
                return
            }
            api.release()
            await first.value
            #expect(model.phase == .ready(url))
            let stored = try Data(contentsOf: url)
            #expect(stored == Data("newer".utf8))
            #expect(entries(in: root).count == 1, "旧的一次没有多写一份")
        }
    }

    @Test("临时目录写不进去：说一句兜底的话，让用户重试")
    func storageFailure() async throws {
        let api = ScriptedMediaAPI()
        let model = ReportVideoModel(
            reportID: 9, api: api, tempRoot: URL(fileURLWithPath: "/dev/null/report-video-tests-unwritable"))
        await model.load()
        #expect(model.phase == .failed(describeError(nil)))
    }
}
