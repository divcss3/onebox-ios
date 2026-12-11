import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolBackup

/// backupContext 造一份工具上下文；`api` 默认是没有任何桩的接口，用到了会得到一个明确的失败。
@MainActor
func backupContext(api: APIClient = APIHarness().api, toasts: ToastCenter = ToastCenter()) -> ToolContext {
    ToolContext(
        api: api,
        identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
        server: ServerInfo(address: ServerAddress("https://box.example.test")!),
        tools: [], toasts: toasts)
}

/// toastMessages 取出某一类提示的全部文字。
@MainActor
func toastMessages(_ toasts: ToastCenter, _ kind: ToastCenter.Kind) -> [String] {
    toasts.toasts.filter { $0.kind == kind }.map(\.message)
}

/// FakePasteboard 是内存里的剪贴板；`refuses` 为真时写进去的内容被吞掉，模拟系统不让写。
@MainActor
final class FakePasteboard: PasteboardWriting {
    var refuses = false
    private var stored: String?

    var string: String? {
        get { stored }
        set { if !refuses { stored = newValue } }
    }
}

// MARK: 样例数据（明显是假的）

func sampleRun(_ id: String, status: String = "ok") -> RunRecord {
    RunRecord(
        id: id, trigger: "schedule", status: status, startedAt: "2026-12-01T08:00:00Z",
        finishedAt: "2026-12-01T08:00:12Z", dbName: "onebox-fixture.db.gz.obx", dbBytes: 1_258_291,
        filesUploaded: 3, filesSkipped: 120, filesFailed: 0, filesBytes: 4_718_592, pruned: 0, error: nil)
}

func sampleSetup(
    client: Bool = true, passphrase: String = "ok", authorized: Bool = true, authInvalid: Bool = false
) -> BackupSetup {
    BackupSetup(client: client, passphrase: passphrase, authorized: authorized, authInvalid: authInvalid)
}

func pendingAuthorization(code: String = "ABCD-EFGH") -> DeviceAuthorization {
    DeviceAuthorization(
        state: "pending", userCode: code, verificationURL: "https://www.google.com/device",
        expiresAt: "2026-12-01T08:30:00Z", error: nil)
}

func sampleStatus(
    setup: BackupSetup = sampleSetup(), ready: Bool = true, running: Bool = false,
    authorization: DeviceAuthorization? = nil, history: [RunRecord]? = nil
) -> BackupStatus {
    BackupStatus(
        setup: setup, ready: ready, running: running, intervalHours: 12, keepCount: 28,
        nextRunAt: running ? nil : "2026-12-01T20:00:00Z", authorization: authorization, warnings: [],
        history: history ?? [sampleRun("r1")])
}

/// 还没连接 Google Drive、其余都配好了的状态。
func unconnectedStatus(authorization: DeviceAuthorization? = nil) -> BackupStatus {
    sampleStatus(
        setup: sampleSetup(authorized: false), ready: false, authorization: authorization, history: [])
}

// MARK: 假接口

/// ScriptedBackupAPI 是按剧本回答的假接口：读状态、授权、运行、断开各自能停在半路，
/// 测试才能在「请求在途」的时候做别的事，验证迟到的结果不会盖掉现状、同一刻连点只发一个请求。
@MainActor
final class ScriptedBackupAPI: BackupAPI {
    /// statuses 依次回答「读状态」，用完后一直回最后一项。回答在请求发出的那一刻就定下，挂起不改变它。
    var statuses: [Result<BackupStatus, ApiError>]
    var authorizeResult: Result<DeviceAuthorization, ApiError> = .success(pendingAuthorization())
    var disconnectFailure: ApiError?
    var runFailure: ApiError?
    /// 为真时对应的请求挂起，直到 `releaseXxx()`；挂起的读取醒来后若任务已被取消，抛 `CancellationError`，和真实的网络层一样。
    var holdStatus = false
    var holdAuthorize = false
    var holdRun = false
    /// cancelledAs 不为空时，挂起的读取被取消后抛这个错误、而不是 `CancellationError`：
    /// 真实的网络层可能把「请求被取消」翻成自己的错误，页面不能把它当成刷新失败。
    var cancelledAs: ApiError?

    private(set) var statusCalls = 0
    private(set) var authorizeCalls = 0
    private(set) var disconnectCalls = 0
    private(set) var runCalls = 0
    private var heldStatus: [CheckedContinuation<Void, Never>] = []
    private var heldAuthorize: [CheckedContinuation<Void, Never>] = []
    private var heldRun: [CheckedContinuation<Void, Never>] = []

    var heldStatusCount: Int { heldStatus.count }
    var heldAuthorizeCount: Int { heldAuthorize.count }
    var heldRunCount: Int { heldRun.count }

    init(statuses: [Result<BackupStatus, ApiError>] = [.success(sampleStatus())]) {
        self.statuses = statuses
    }

    func releaseStatus() {
        let waiting = heldStatus
        heldStatus = []
        for continuation in waiting { continuation.resume() }
    }

    func releaseAuthorize() {
        let waiting = heldAuthorize
        heldAuthorize = []
        for continuation in waiting { continuation.resume() }
    }

    func releaseRun() {
        let waiting = heldRun
        heldRun = []
        for continuation in waiting { continuation.resume() }
    }

    func status() async throws -> BackupStatus {
        let scripted = statuses[min(statusCalls, statuses.count - 1)]
        statusCalls += 1
        if holdStatus {
            await withCheckedContinuation { heldStatus.append($0) }
            if Task.isCancelled, let cancelledAs { throw cancelledAs }
            try Task.checkCancellation()
        }
        return try scripted.get()
    }

    func authorize() async throws -> DeviceAuthorization {
        authorizeCalls += 1
        let scripted = authorizeResult
        if holdAuthorize { await withCheckedContinuation { heldAuthorize.append($0) } }
        return try scripted.get()
    }

    func disconnect() async throws {
        disconnectCalls += 1
        if let disconnectFailure { throw disconnectFailure }
    }

    func run() async throws {
        runCalls += 1
        let failure = runFailure
        if holdRun { await withCheckedContinuation { heldRun.append($0) } }
        if let failure { throw failure }
    }
}
