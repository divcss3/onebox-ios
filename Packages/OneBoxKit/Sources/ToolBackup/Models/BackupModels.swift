import Foundation

/// RunRecord 是一次备份的结果；字段名与 Web `types.ts` 的 `RunRecord` 一致。
public struct RunRecord: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    /// trigger 是 `schedule`（定时）或 `manual`（手动）。
    public let trigger: String
    /// status 现在是 `ok`、`partial`、`failed`；服务器日后加了新值也不能让整份状态读不出来，所以按字符串收，展示时再翻译。
    public let status: String
    public let startedAt: String
    public let finishedAt: String?
    /// dbName 与 dbBytes 在数据库备份没传上去时没有。
    public let dbName: String?
    /// dbBytes 是加密压缩后上传的大小。
    public let dbBytes: Int?
    public let filesUploaded: Int
    /// filesSkipped 是与网盘上一致、没有重传的文件数。
    public let filesSkipped: Int
    public let filesFailed: Int
    public let filesBytes: Int
    /// pruned 是按保留份数清掉的旧数据库备份数。
    public let pruned: Int
    public let error: String?

    enum CodingKeys: String, CodingKey {
        case id, trigger, status, pruned, error
        case startedAt = "started_at"
        case finishedAt = "finished_at"
        case dbName = "db_name"
        case dbBytes = "db_bytes"
        case filesUploaded = "files_uploaded"
        case filesSkipped = "files_skipped"
        case filesFailed = "files_failed"
        case filesBytes = "files_bytes"
    }
}

/// DeviceAuthorization 是 Google 设备码授权的进度：`pending` 时展示授权码与网址，`failed` 时展示原因。
public struct DeviceAuthorization: Codable, Sendable, Equatable {
    /// state 是 `pending`（等管理员在 Google 的页面输入授权码）或 `failed`（这次授权没成功，`error` 是原因）。
    public let state: String
    public let userCode: String?
    public let verificationURL: String?
    public let expiresAt: String?
    public let error: String?

    public var isPending: Bool { state == "pending" }

    /// failureMessage 是授权失败的原因；不在失败态时为 nil。
    public var failureMessage: String? { state == "failed" ? error : nil }

    enum CodingKeys: String, CodingKey {
        case state, error
        case userCode = "user_code"
        case verificationURL = "verification_url"
        case expiresAt = "expires_at"
    }
}

/// BackupSetup 说明三项前置条件各自配好了没有。
public struct BackupSetup: Codable, Sendable, Equatable {
    /// client 表示「系统管理」里填了 Google 客户端 ID 和密钥。
    public let client: Bool
    /// passphrase 是备份口令的状态：`ok`、`missing` 或 `short`。
    public let passphrase: String
    public let authorized: Bool
    /// authInvalid 表示令牌存着，但 Google 已经不认了。
    public let authInvalid: Bool

    enum CodingKeys: String, CodingKey {
        case client, passphrase, authorized
        case authInvalid = "auth_invalid"
    }
}

/// BackupStatus 是 `GET /api/backup/status` 的全部内容。
public struct BackupStatus: Codable, Sendable, Equatable {
    public let setup: BackupSetup
    /// ready 表示三项都配齐了，备份会按时进行。
    public let ready: Bool
    public var running: Bool
    public let intervalHours: Int
    public let keepCount: Int
    public var nextRunAt: String?
    public var authorization: DeviceAuthorization?
    public let warnings: [String]
    /// history 新的在前。
    public let history: [RunRecord]

    enum CodingKeys: String, CodingKey {
        case setup, ready, running, warnings, history, authorization
        case intervalHours = "interval_hours"
        case keepCount = "keep_count"
        case nextRunAt = "next_run_at"
    }
}
