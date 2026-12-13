import Foundation

/// FundPreferences 记住持仓页的两个偏好：排序，以及「持仓」一节是展开还是收起。
/// 键与存的字符串都沿用 Web 的 `localStorage`（`fund.sort` 是 JSON）；持仓展开用 `fund.holdings.open.v2`（旧键 `fund.holdings.open` 只作一次性迁移）：
/// 没存过、存坏了都回到默认值，不因为一个坏值让页面起不来。
/// 只存套件名，每次读写都现取 `UserDefaults`：它在 Swift 6 下不能随便跨并发域传，而取一次的开销可以忽略。
public struct FundPreferences: Sendable {
    static let sortKey = "fund.sort"
    /// holdingsOpenKey 是旧键，只用来判断要不要做一次迁移。
    static let holdingsOpenKey = "fund.holdings.open"
    /// holdingsOpenKeyV2 是当前键：改版后默认展开，老用户即便曾收起也会先看到展开一次。
    static let holdingsOpenKeyV2 = "fund.holdings.open.v2"

    /// suiteName 是 `UserDefaults` 的套件名；为空用应用自己的标准存储。
    let suiteName: String?

    /// init 在测试里传一个独一无二的套件名，才不会碰到真实数据。
    public init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    public func readSort() -> FundSort {
        guard let raw = defaults.string(forKey: Self.sortKey), let data = raw.data(using: .utf8),
            let sort = try? JSONDecoder().decode(FundSort.self, from: data)
        else { return .standard }
        return sort
    }

    public func write(sort: FundSort) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(sort), let text = String(data: data, encoding: .utf8) else { return }
        defaults.set(text, forKey: Self.sortKey)
    }

    /// readHoldingsOpen 只有 v2 里明确存了 `false` 才收起；没存过 v2 一律展开（不复用旧键里的 `false`）。
    public func readHoldingsOpen() -> Bool {
        let key = Self.holdingsOpenKeyV2
        if defaults.object(forKey: key) == nil {
            migrateHoldingsOpenIfNeeded()
        }
        return defaults.string(forKey: key) != "false"
    }

    public func write(holdingsOpen: Bool) {
        defaults.set(String(holdingsOpen), forKey: Self.holdingsOpenKeyV2)
    }

    /// migrateHoldingsOpenIfNeeded 把没有 v2 的用户默认写成展开，旧键只归档、不再读。
    private func migrateHoldingsOpenIfNeeded() {
        defaults.set("true", forKey: Self.holdingsOpenKeyV2)
    }
}
