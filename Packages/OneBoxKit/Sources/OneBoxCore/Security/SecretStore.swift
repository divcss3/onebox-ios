/// SecretStore 是存机密（敲门口令、门禁令牌、会话令牌）的地方：一个名字对一个字符串。
///
/// 真机上是钥匙串（`KeychainSecretStore`）；测试与夹具模式用内存里的（`InMemorySecretStore`），绝不碰真实钥匙串。
/// 存的值不会出现在错误或日志里。空字符串不是一个有效的机密：写入空串等于删除这一项，两种实现一致。
public protocol SecretStore: Sendable {
    /// read 读一项，没有就返回 `nil`。
    func read(_ key: String) throws -> String?
    /// write 写一项，已有就覆盖。
    func write(_ value: String, for key: String) throws
    /// remove 删一项；本来就没有也不算错。
    func remove(_ key: String) throws
    /// removeAll 删掉这个存储里的全部项（退出连接、重置时用）。
    func removeAll() throws
}

/// SecretStoreError 是存取机密失败的原因。不带任何值：机密不进错误，也就不会进日志。
public enum SecretStoreError: Error, Equatable, Sendable {
    /// keychain 是钥匙串返回了意料之外的状态码（`OSStatus`）。
    case keychain(Int32)
    /// corrupted 是存着的东西读出来不是合法的文本，被别的程序写坏了。
    case corrupted
}
