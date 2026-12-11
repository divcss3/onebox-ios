/// OneBoxTestSupport 只给测试用：共享的替身与夹具读取；生产目标不得依赖它（有架构测试守着）。
public enum OneBoxTestSupport {
    /// fixturesFolderName 是夹具目录的名字，与 `frontend/iOS/Fixtures/` 对应。
    public static let fixturesFolderName = "Fixtures"
}
