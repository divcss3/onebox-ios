import Foundation
import Synchronization

/// ServerAddressStore 记着用户连的是哪台服务器。
///
/// 服务器地址不是机密（它本来就印在敲门链接里、也会出现在日志与错误信息里），所以不放钥匙串，放 `UserDefaults`。
/// 读写都不会失败：读不出来就当作没有，让用户重新连一次。
public protocol ServerAddressStore: Sendable {
    func read() -> ServerAddress?
    /// write 记下服务器地址；`nil` 表示忘记它。
    func write(_ address: ServerAddress?)
}

/// UserDefaultsServerAddressStore 把服务器地址存在 `UserDefaults` 里。
///
/// 只存套件名与键，每次读写都现取 `UserDefaults`：它在 Swift 6 下不能随便跨并发域传，而取一次的开销可以忽略。
public struct UserDefaultsServerAddressStore: ServerAddressStore {
    /// defaultKey 是存地址用的键。
    public static let defaultKey = "server_address"

    private let suiteName: String?
    private let key: String

    /// init 的 `suiteName` 为空表示用应用自己的标准存储；测试传一个独一无二的名字，才不会碰到真实数据。
    public init(suiteName: String? = nil, key: String = Self.defaultKey) {
        self.suiteName = suiteName
        self.key = key
    }

    private var defaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    public func read() -> ServerAddress? {
        defaults.string(forKey: key).flatMap { ServerAddress($0) }
    }

    public func write(_ address: ServerAddress?) {
        if let address {
            defaults.set(address.description, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

/// InMemoryServerAddressStore 把服务器地址放在内存里。给单元测试和夹具模式用，保证它们不碰真实的 `UserDefaults`。
public final class InMemoryServerAddressStore: ServerAddressStore {
    private let address: Mutex<ServerAddress?>

    public init(_ initial: ServerAddress? = nil) {
        address = Mutex(initial)
    }

    public func read() -> ServerAddress? {
        address.withLock { $0 }
    }

    public func write(_ newValue: ServerAddress?) {
        address.withLock { $0 = newValue }
    }
}
