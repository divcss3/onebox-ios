import Foundation
import Observation
import OneBoxCore

/// ReportVideoModel 是详情里那段已截取的视频：保存下来的就是要提交的那一段，这里看到什么，上游就收到什么。
/// Web 的 `<video>` 把地址交给浏览器、边下边播；App 的播放器要带登录凭据才取得到，所以先带着凭据整段下载到临时目录再播。
/// 打开详情不下载，等用户点播放（或失败后点重试）才调用 `load()`；下载的进展与失败（服务器的原话或网络的原因）由这里说明。
/// 详情关掉、模型随之释放时，临时文件跟着删除。
@MainActor @Observable
public final class ReportVideoModel {
    public enum Phase: Equatable, Sendable {
        /// idle 是还没点播放：详情里只摆一个播放按钮，不下载。
        case idle
        case loading
        /// ready 带着下载好的本地文件。
        case ready(URL)
        case failed(String)
    }

    public private(set) var phase: Phase = .idle

    private let reportID: Int
    private let api: any WeizhangReportMediaAPI
    private let tempRoot: URL
    private let gate = LatestGate()
    @ObservationIgnored private var stored: URL?

    public init(
        reportID: Int, api: any WeizhangReportMediaAPI, tempRoot: URL = FileManager.default.temporaryDirectory
    ) {
        self.reportID = reportID
        self.api = api
        self.tempRoot = tempRoot
    }

    isolated deinit {
        if let stored { TempVideoStore.remove(stored, in: tempRoot) }
    }

    /// load 下载视频并落到临时目录。已经下好的不再下；上一次失败了就再来一次。
    /// 调用方是详情上随「播放」按钮递增的 `.task(id:)`：详情关掉时它被取消，取消之后迟到的回答一概丢掉，不留文件。
    public func load() async {
        if case .ready = phase { return }
        let ticket = gate.begin()
        phase = .loading
        do {
            let data = try await api.reportVideo(id: reportID)
            if Task.isCancelled { return }
            guard gate.isCurrent(ticket) else { return }
            let url = try TempVideoStore.store(data, as: "report-\(reportID).mp4", in: tempRoot)
            stored = url
            phase = .ready(url)
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            guard gate.isCurrent(ticket) else { return }
            phase = .failed(describeError(error))
        }
    }

    /// retry 是下载失败之后的「重试」。
    public func retry() async {
        await load()
    }
}
