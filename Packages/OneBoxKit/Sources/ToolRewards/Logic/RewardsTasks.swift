import Foundation

/// TaskLine 是页面上的一行任务：同一类、同一设备、同一原因和标题的任务合并成一行。
public struct TaskLine: Sendable, Equatable, Identifiable {
    /// id 是合并用的键，也是列表里这一行的身份。
    public let id: String
    public let category: TaskCategory
    /// note 是类别的说法：「未完成」「已完成」「账号没有」「脚本不处理」。
    public let note: String
    public let name: String
    /// device 是「电脑」「手机」；不分设备，或名字里已经写明时是空串。
    public let device: String
    public let title: String
    public var count: Int
    /// hint 是一句话的缘由，没有就是空串。
    public let hint: String
    /// points 是合起来拿到的积分；全都没核实时是 nil，不当成 0。
    public var points: Int?
}

/// TaskGroups 是整理好的任务：没做完的、做完了的，以及账号没有和脚本不处理的。
public struct TaskGroups: Sendable, Equatable {
    public var incomplete: [TaskLine] = []
    public var completed: [TaskLine] = []
    /// other 是账号没有的和脚本不处理的：不是「没做好」，单独放，页面默认收起。
    public var other: [TaskLine] = []
}

/// PunchCardLine 是一张打卡卡片在页面上的写法。
public struct PunchCardLine: Sendable, Equatable {
    public let title: String
    /// progress 是「2 / 5 步」；脚本没给步数就是空串。
    public let progress: String
    /// remaining 是「可拿 50 分」；完成了、没有或没核实时是空串。
    public let remaining: String
    /// locked 是「另有 2 步还没解锁」；没有是空串。
    public let locked: String
    public let done: Bool
}

/// RewardsTasks 把脚本给的任务整理成页面上的行，口径逐条对应 Web 的 `tasks.ts`。
public enum RewardsTasks {
    /// deviceInName 里的任务，名字里已经写明手机还是电脑，再标一次设备会读出矛盾：手机搜索额度是在电脑端读到的。
    private static let deviceInName: Set<String> = ["desktop-search-quota", "mobile-search-quota"]

    private static func device(of platform: String) -> String {
        switch platform {
        case "desktop": RewardsMessages.deviceDesktop
        case "mobile": RewardsMessages.deviceMobile
        default: ""
        }
    }

    private static func note(of category: TaskCategory) -> String {
        switch category {
        case .incomplete: RewardsMessages.noteIncomplete
        case .completed: RewardsMessages.noteCompleted
        case .unavailable: RewardsMessages.noteUnavailable
        case .notApplicable: RewardsMessages.noteNotApplicable
        }
    }

    /// quotaUnavailableHint 把额度读不到的两种缘由分开说：手机搜索额度读不到多半是账号等级不够，其余才是读取失败。
    /// 等级的说法是经验判断，不是微软的规定，所以只说「通常」。
    private static func quotaUnavailableHint(activity: String, level: String) -> String {
        guard activity == "mobile-search-quota" else { return RewardsMessages.quotaUnreadable }
        return level == "1" ? RewardsMessages.mobileQuotaLevel1 : RewardsMessages.mobileQuotaOther
    }

    private static func hint(of item: TaskItem, level: String) -> String {
        if item.reason == "quota-unavailable" {
            return quotaUnavailableHint(activity: item.activity, level: level)
        }
        if let known = RewardsMessages.reasons[item.reason] { return known }
        // 脚本新增了这里还不认识的原因：没做完的任务把它的原话带上，免得只剩一个「未完成」；别的类别没必要。
        return item.category == .incomplete && !item.message.isEmpty
            ? RewardsMessages.quietErrorPrefix + item.message : ""
    }

    private static func addPoints(_ total: Int?, _ more: Int?) -> Int? {
        if total == nil, more == nil { return nil }
        return (total ?? 0) + (more ?? 0)
    }

    /// describe 把任务翻成中文、相同的合并、按「没做完 / 做完了 / 其他」分开。
    /// `level` 是账号等级，只用来解释手机搜索额度为什么读不到。
    public static func describe(_ tasks: AccountTasks, level: String) -> TaskGroups {
        var lines: [TaskLine] = []
        var positions: [String: Int] = [:]
        for item in tasks.items {
            let deviceName = deviceInName.contains(item.activity) ? "" : device(of: item.platform)
            // 按页面上看得到的设备分组：额度类任务在两个平台各读一次，页面上写不出区别，就合成一行、数两次。
            let key = [item.category.rawValue, item.activity, deviceName, item.reason, item.title].joined(
                separator: "\u{0}")
            if let position = positions[key] {
                lines[position].count += 1
                lines[position].points = addPoints(lines[position].points, item.points)
                continue
            }
            positions[key] = lines.count
            lines.append(
                TaskLine(
                    id: key, category: item.category, note: note(of: item.category),
                    name: RewardsMessages.activityNames[item.activity]
                        ?? (item.label.isEmpty ? item.activity : item.label),
                    device: deviceName, title: item.title, count: 1, hint: hint(of: item, level: level),
                    points: item.points))
        }
        var groups = TaskGroups()
        for line in lines {
            switch line.category {
            case .incomplete: groups.incomplete.append(line)
            case .completed: groups.completed.append(line)
            case .unavailable, .notApplicable: groups.other.append(line)
            }
        }
        return groups
    }

    /// summarize 写成「未完成 9 项 · 已完成 4 项 · 其他 7 项」，数量为零的不写；全是零就是空串。
    public static func summarize(_ counts: TaskCounts) -> String {
        var parts: [String] = []
        if counts.incomplete > 0 { parts.append(RewardsMessages.summaryIncomplete(counts.incomplete)) }
        if counts.completed > 0 { parts.append(RewardsMessages.summaryCompleted(counts.completed)) }
        let other = counts.unavailable + counts.notApplicable
        if other > 0 { parts.append(RewardsMessages.summaryOther(other)) }
        return parts.joined(separator: " · ")
    }

    public static func describe(_ card: PunchCard) -> PunchCardLine {
        let known = card.doneSteps != nil && card.totalSteps != nil
        let isUntitled = card.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return PunchCardLine(
            title: isUntitled ? RewardsMessages.punchCardUnnamed : card.title,
            progress: known
                ? RewardsMessages.punchProgress(done: card.doneSteps ?? 0, total: card.totalSteps ?? 0) : "",
            remaining: !card.complete && (card.pointsAvailable ?? 0) > 0
                ? RewardsMessages.punchRemaining(RewardsFormat.points(card.pointsAvailable)) : "",
            locked: (card.lockedSteps ?? 0) > 0 ? RewardsMessages.punchLocked(card.lockedSteps ?? 0) : "",
            done: card.complete)
    }
}
