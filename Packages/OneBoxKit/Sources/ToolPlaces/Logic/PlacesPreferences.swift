import Foundation
import Synchronization

/// FavoritesStore 记着「我的收藏」：点过爱心的条目编号，按登录的邮箱分开放，同一台手机换人登录看不到上一个人的收藏。
/// 编号是服务器上影像库里的编号；影像库整个重建、编号重新排过之后，旧的收藏会指向别的照片，这是已知的限制（见 `docs/places.md`）。
protocol FavoritesStore: Sendable {
    func read(owner: String) -> Set<String>
    func write(_ ids: Set<String>, owner: String)
}

/// UserDefaultsFavoritesStore 把收藏存在 `UserDefaults` 里：它不是凭据，不必进钥匙串。
/// 只存套件名，每次读写都现取 `UserDefaults`：它在 Swift 6 下不能随便跨并发域传，而取一次的开销可以忽略。
struct UserDefaultsFavoritesStore: FavoritesStore {
    static let keyPrefix = "places.favorites."

    /// suiteName 是 `UserDefaults` 的套件名；为空用应用自己的标准存储。测试里传一个独一无二的名字，才不会碰到真实数据。
    let suiteName: String?

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    /// key 里的邮箱转成小写：登录时大小写不同的同一个邮箱是同一个人。
    private func key(_ owner: String) -> String { Self.keyPrefix + owner.lowercased() }

    func read(owner: String) -> Set<String> {
        Set(defaults.stringArray(forKey: key(owner)) ?? [])
    }

    func write(_ ids: Set<String>, owner: String) {
        defaults.set(ids.sorted(), forKey: key(owner))
    }
}

/// MemoryFavoritesStore 把收藏放在内存里：夹具模式与单元测试用，保证它们不碰真实的 `UserDefaults`，
/// 界面测试里点过的爱心也不会留到下一次启动。
final class MemoryFavoritesStore: FavoritesStore {
    private let storage = Mutex<[String: Set<String>]>([:])

    func read(owner: String) -> Set<String> {
        storage.withLock { $0[owner.lowercased()] ?? [] }
    }

    func write(_ ids: Set<String>, owner: String) {
        storage.withLock { $0[owner.lowercased()] = ids }
    }
}
