import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// VideoIntakeModel 管「新建举报」里选了视频之后的头两件事，逻辑对应 Web `useReportEditor` 的选视频、上传、识别、放弃：
/// 选好视频马上同时开始两件互不等待的事——整段视频按 8 MiB 一片传给服务器（断了能续传，只用在保存时截取选中的一段），
/// 和在本机取首帧、只把这一张图交给服务器的 OCR 读出时间与位置。
@MainActor @Observable
public final class VideoIntakeModel {
    /// Phase 是上传与识别各自走到哪一步。
    public enum Phase: Sendable, Equatable {
        case idle
        case working
        case done
        case failed
    }

    public struct UploadState: Sendable, Equatable {
        public var phase = Phase.idle
        /// sent 与 total 是服务器已经收到的字节数与视频总大小。
        public var sent: Int64 = 0
        public var total: Int64 = 0
        /// sessionID 一建好会话就记下：传到一半放弃时，才找得到服务器上已经收到的分片。
        public var sessionID = ""
        public var error = ""

        /// percent 向下取整：还差一点时仍是 99，没传完不写 100。
        public var percent: Int { total > 0 ? Int(Double(sent) / Double(total) * 100) : 0 }
    }

    public struct RecognitionState: Sendable, Equatable {
        public var phase = Phase.idle
        /// message 在完成时是识别到了什么、缺什么，失败时是原因。
        public var message = ""
    }

    /// video 是选好的视频，没选时是 nil。
    public private(set) var video: PickedVideo?
    public private(set) var upload = UploadState()
    public private(set) var recognition = RecognitionState()
    /// frameResult 是首帧读到的内容，摆在画面下面让用户核对；还没读完或整个读失败时是 nil。
    public private(set) var frameResult: WeizhangFrameResult?
    /// isImporting 为真时，选好的视频正在从相册或「文件」落到本 App 的临时目录：几 GB 的视频要拷好几秒，界面要说明在忙。
    public private(set) var isImporting = false
    /// onRecognized 在首帧识别出结果之后调用：新建举报的表单据此填违法时间、定位。
    @ObservationIgnored public var onRecognized: (@MainActor (WeizhangFrameResult) -> Void)?
    /// onDiscard 在丢掉当前视频之后调用（换视频、放弃、保存之后）：新建举报的表单据此回到初始状态。
    @ObservationIgnored public var onDiscard: (@MainActor () -> Void)?

    private let uploadAPI: any WeizhangUploadAPI
    private let recognizeAPI: any WeizhangRecognizeAPI
    private let grabber: any FrameGrabbing
    private let uploader: VideoUploader
    private let toasts: ToastCenter
    private let maxVideoBytes: @MainActor () -> Int64?
    private let tempRoot: URL
    private let uploadGate = LatestGate()
    private let recognizeGate = LatestGate()
    @ObservationIgnored private var uploadTask: Task<Void, Never>?
    @ObservationIgnored private var recognizeTask: Task<Void, Never>?
    /// removal 是放弃时请求服务器删视频的那个请求：下一次上传要等它落地（见 `startUpload`），新会话建不出来，就不会有第二个删除与它重叠；
    /// 删失败也算落地，所以它从不抛错。
    @ObservationIgnored private var removal: Task<Void, Never>?
    /// uploadFailedOffline 记着上一次上传是不是因为没连上服务器而失败：回到前台时，只有这种失败值得自动接着传。
    @ObservationIgnored private var uploadFailedOffline = false

    /// init 的 `maxVideoBytes` 是启动信息里的视频大小上限（`WeizhangMeta.maxVideoBytes`）；还没取到时是 nil，不检查。
    public init(
        uploadAPI: any WeizhangUploadAPI, recognizeAPI: any WeizhangRecognizeAPI,
        grabber: any FrameGrabbing = AVFrameGrabber(), uploader: VideoUploader? = nil, toasts: ToastCenter,
        maxVideoBytes: @escaping @MainActor () -> Int64? = { nil },
        tempRoot: URL = FileManager.default.temporaryDirectory
    ) {
        self.uploadAPI = uploadAPI
        self.recognizeAPI = recognizeAPI
        self.grabber = grabber
        self.uploader = uploader ?? VideoUploader(api: uploadAPI)
        self.toasts = toasts
        self.maxVideoBytes = maxVideoBytes
        self.tempRoot = tempRoot
    }

    isolated deinit {
        uploadTask?.cancel()
        recognizeTask?.cancel()
        if let video { TempVideoStore.remove(video.url, in: tempRoot) }
    }

    /// hasVideo 为真时，离开这一页会丢掉上传与识别的进展，外壳据此在切换应用前确认。
    public var hasVideo: Bool { video != nil }

    // MARK: 选视频与清理

    /// admit 在视频太大时提示用户并返回 false。选视频之前就能知道大小的来源（「文件」）先问它，免得白白拷贝一个几 GB 的文件。
    public func admit(size: Int64) -> Bool {
        guard let limit = maxVideoBytes(), size > limit else { return true }
        toasts.error(WeizhangMessages.videoTooLarge(gigabytes: Int(limit / (1 << 30))))
        return false
    }

    /// importVideo 等 `load` 把选中的视频落到临时目录，再交给 `choose`。`load` 回 nil 是用户没选（取消了选择），什么也不做；
    /// 失败时说明原因，原来的视频原样留着。导入期间 `isImporting` 为真，不接受第二次选择。
    public func importVideo(_ load: () async throws -> PickedVideo?) async {
        guard !isImporting else { return }
        isImporting = true
        defer { isImporting = false }
        do {
            if let picked = try await load() { choose(picked) }
        } catch is CancellationError {
            return
        } catch {
            toasts.error(describeError(error, fallback: WeizhangMessages.importFailed))
        }
    }

    /// choose 开始处理一段选好的视频：换掉原来的，同时开始上传与识别。
    public func choose(_ picked: PickedVideo) {
        guard admit(size: picked.size) else {
            TempVideoStore.remove(picked.url, in: tempRoot)
            return
        }
        discard()
        video = picked
        startUpload(picked)
        recognize(picked)
    }

    /// discard 丢掉当前这段视频的一切，回到没选视频的样子。
    /// 服务器上的上传会话不动：换视频、离开页面之后再选回同一个文件还能接着用，保存之后服务器已经用掉了它，
    /// 没人再来的由服务器在会话没动静一段时间后清理。用户明确放弃要用 `giveUp`。
    public func discard() {
        uploadGate.invalidate()
        recognizeGate.invalidate()
        uploadTask?.cancel()
        uploadTask = nil
        recognizeTask?.cancel()
        recognizeTask = nil
        if let video { TempVideoStore.remove(video.url, in: tempRoot) }
        video = nil
        frameResult = nil
        upload = UploadState()
        recognition = RecognitionState()
        uploadFailedOffline = false
        onDiscard?()
    }

    /// giveUp 是用户明确放弃这段视频：除了 `discard` 的一切，还请服务器把已经收到的视频删掉，不让它留在硬盘上。
    public func giveUp() {
        let id = upload.sessionID
        discard()
        guard !id.isEmpty else { return }
        let api = uploadAPI
        removal = Task { try? await api.deleteUpload(id: id) }
    }

    /// retryUpload 接着传：会话还在，服务器已经有的分片不会重传。还在传的时候点了没有用，不另起一条。
    public func retryUpload() {
        guard upload.phase != .working, let video else { return }
        startUpload(video)
    }

    /// retryRecognition 重新取首帧识别；还在识别的时候点了没有用。
    public func retryRecognition() {
        guard recognition.phase != .working, let video else { return }
        recognize(video)
    }

    /// recognizeFrame 用用户在播放器里选中的当前画面重新识别时间和位置，不重新取首帧；还在识别的时候点了没有用。
    public func recognizeFrame(jpeg: Data) {
        guard recognition.phase != .working, video != nil else { return }
        let ticket = beginRecognition()
        recognizeTask = Task { [weak self] in
            guard let self else { return }
            await submitRecognition(jpeg: jpeg, ticket: ticket)
        }
    }

    /// foregrounded 在 App 回到前台时调用：上传时进了后台，进行中的请求会随 App 一起被挂起，回来多半已经断了；
    /// 是没连上服务器造成的失败就自动接着传（会话还在，已经收到的分片不会重传），别的失败要用户看过原因再点「重试」。
    public func foregrounded() {
        if upload.phase == .failed, uploadFailedOffline { retryUpload() }
    }

    /// waitForUpload 等当前的上传任务收场，测试用。
    func waitForUpload() async { await uploadTask?.value }

    /// waitForRecognition 等当前的识别任务收场，测试用。
    func waitForRecognition() async { await recognizeTask?.value }

    /// waitForRemoval 等放弃时发出的删除请求落地，测试用。
    func waitForRemoval() async { await removal?.value }

    // MARK: 上传

    private func startUpload(_ picked: PickedVideo) {
        let ticket = uploadGate.begin()
        upload = UploadState(phase: .working, sent: 0, total: picked.size)
        uploadFailedOffline = false
        let pending = removal
        uploadTask = Task { [weak self] in
            // 会话编号只由文件的名字、大小、修改时间决定：放弃后马上选回同一个文件时，要等删除落地再建会话，
            // 否则迟到的删除请求会把新建的会话一起删掉。
            await pending?.value
            guard let self, uploadGate.isCurrent(ticket) else { return }
            await runUpload(picked, ticket: ticket)
        }
    }

    private func runUpload(_ picked: PickedVideo, ticket: LatestGate.Ticket) async {
        do {
            let session = try await uploader.upload(
                LocalVideoFile(picked),
                onSession: { [weak self] session in await self?.sessionStarted(session, ticket: ticket) },
                onProgress: { [weak self] progress in await self?.progressed(progress, ticket: ticket) })
            guard uploadGate.isCurrent(ticket) else { return }
            upload.sessionID = session.id
            upload.phase = .done
        } catch {
            guard uploadGate.isCurrent(ticket), !(error is CancellationError) else { return }
            upload.phase = .failed
            upload.error = weizhangUserMessage(error, fallback: WeizhangMessages.uploadFailed)
            uploadFailedOffline = (error as? ApiError)?.isNetwork ?? false
        }
    }

    /// sessionStarted 记下会话编号。已经放弃的上传不能再写：那个编号可能已经属于新的一次上传。
    private func sessionStarted(_ session: WeizhangUploadSession, ticket: LatestGate.Ticket) {
        guard uploadGate.isCurrent(ticket) else { return }
        upload.sessionID = session.id
    }

    /// progressed 记下进度。已经放弃的上传不能再写：新的一次上传的进度从零算起。
    private func progressed(_ progress: WeizhangUploadProgress, ticket: LatestGate.Ticket) {
        guard uploadGate.isCurrent(ticket) else { return }
        upload.sent = progress.sent
        upload.total = progress.total
    }

    // MARK: 识别

    private func beginRecognition() -> LatestGate.Ticket {
        let ticket = recognizeGate.begin()
        recognition = RecognitionState(phase: .working, message: "")
        frameResult = nil
        return ticket
    }

    private func recognize(_ picked: PickedVideo) {
        let ticket = beginRecognition()
        recognizeTask = Task { [weak self] in
            guard let self else { return }
            await runRecognition(picked, ticket: ticket)
        }
    }

    private func runRecognition(_ picked: PickedVideo, ticket: LatestGate.Ticket) async {
        do {
            let frame = try await grabber.firstFrame(of: picked.url)
            guard recognizeGate.isCurrent(ticket) else { return }
            await submitRecognition(jpeg: frame.jpeg, ticket: ticket)
        } catch {
            finishRecognition(error: error, ticket: ticket)
        }
    }

    private func submitRecognition(jpeg: Data, ticket: LatestGate.Ticket) async {
        do {
            let result = try await recognizeAPI.recognizeFrame(jpeg: jpeg)
            guard recognizeGate.isCurrent(ticket) else { return }
            frameResult = result
            recognition = RecognitionState(phase: .done, message: WeizhangPresentation.recognitionSummary(result))
            onRecognized?(result)
        } catch {
            finishRecognition(error: error, ticket: ticket)
        }
    }

    private func finishRecognition(error: any Error, ticket: LatestGate.Ticket) {
        guard recognizeGate.isCurrent(ticket), !(error is CancellationError) else { return }
        recognition = RecognitionState(
            phase: .failed,
            message: weizhangUserMessage(error, fallback: WeizhangMessages.recognitionFailed))
    }
}
