import Foundation

/// RewardsTone 是一个状态的语气：决定颜色，但颜色不是唯一的信息，旁边总有一个词。
public enum RewardsTone: Sendable, Equatable {
    case success, warning, danger, muted
}

/// StatusLook 是一次运行或一个账号的结果在页面上的长相。
public struct StatusLook: Sendable, Equatable {
    public let label: String
    public let tone: RewardsTone
}

/// RewardsStatus 把脚本给的结果词翻成页面上的说法，口径对应 Web 的 `status.ts`。
public enum RewardsStatus {
    /// 认不出的状态最多显示这么多个字，免得一个新状态把整行撑坏。
    private static let maxRawLength = 24

    /// 取值来自 Rewards 控制接口文档里的「运行结果」与「账号结果」；认不出的原样显示，别让一个新状态把整行弄空。
    private static let tones: [String: RewardsTone] = [
        "completed": .success,
        "partial": .warning,
        "skipped": .muted,
        "failed": .danger,
        "interrupted": .danger,
        "cancelled": .muted,
        "running": .muted,
        "pending": .muted,
    ]

    public static func describe(_ status: String) -> StatusLook {
        let key = status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if key.isEmpty { return StatusLook(label: RewardsMessages.statusUnknown, tone: .muted) }
        if let label = RewardsMessages.statusLabels[key], let tone = tones[key] {
            return StatusLook(label: label, tone: tone)
        }
        return StatusLook(label: String(key.prefix(maxRawLength)), tone: .muted)
    }
}
