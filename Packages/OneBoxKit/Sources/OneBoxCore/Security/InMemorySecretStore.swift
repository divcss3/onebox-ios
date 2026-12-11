import Synchronization

/// InMemorySecretStore 把机密放在内存里，进程一退就没了。给单元测试和夹具模式用，保证它们碰不到真实的钥匙串。
public final class InMemorySecretStore: SecretStore {
    private let items: Mutex<[String: String]>

    public init(_ initial: [String: String] = [:]) {
        items = Mutex(initial)
    }

    public func read(_ key: String) throws -> String? {
        items.withLock { $0[key] }
    }

    public func write(_ value: String, for key: String) throws {
        if value.isEmpty { return try remove(key) }
        items.withLock { $0[key] = value }
    }

    public func remove(_ key: String) throws {
        items.withLock { _ = $0.removeValue(forKey: key) }
    }

    public func removeAll() throws {
        items.withLock { $0.removeAll() }
    }
}
