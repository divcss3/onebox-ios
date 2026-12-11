import OneBoxCore
import Testing

@Suite("InMemorySecretStore")
struct InMemorySecretStoreTests {
    @Test("满足机密存储的契约")
    func satisfiesTheContract() throws {
        try checkSecretStoreContract(InMemorySecretStore())
    }

    @Test("可以带着初始内容创建")
    func canStartWithContents() throws {
        let store = InMemorySecretStore(["gate_secret": "FixtureSecret_0000000001"])

        #expect(try store.read("gate_secret") == "FixtureSecret_0000000001")
    }

    @Test("两个实例互不相干")
    func instancesAreIndependent() throws {
        let first = InMemorySecretStore()
        let second = InMemorySecretStore()

        try first.write("FixtureSecret_0000000001", for: "gate_secret")

        #expect(try second.read("gate_secret") == nil)
    }
}
