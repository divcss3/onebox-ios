import OneBoxCore
import Testing

/// checkSecretStoreContract 是机密存储的契约：内存与钥匙串两种实现都得满足，用的全是明显的假值。
func checkSecretStoreContract(_ store: some SecretStore) throws {
    #expect(try store.read("missing") == nil)

    try store.write("FixtureSecret_0000000001", for: "gate_secret")
    #expect(try store.read("gate_secret") == "FixtureSecret_0000000001")

    try store.write("FixtureSecret_0000000002", for: "gate_secret")
    #expect(try store.read("gate_secret") == "FixtureSecret_0000000002")

    try store.write("FixtureSession_0000000001", for: "session_token")
    #expect(try store.read("gate_secret") == "FixtureSecret_0000000002")
    #expect(try store.read("session_token") == "FixtureSession_0000000001")

    try store.remove("gate_secret")
    #expect(try store.read("gate_secret") == nil)
    #expect(try store.read("session_token") == "FixtureSession_0000000001")
    try store.remove("gate_secret")
    try store.remove("never_there")

    let unicode = "令牌 🔐 ünïcode"
    let long = String(repeating: "x", count: 8_192)
    try store.write(unicode, for: "unicode")
    try store.write(long, for: "long")
    #expect(try store.read("unicode") == unicode)
    #expect(try store.read("long") == long)

    try store.write("", for: "session_token")
    #expect(try store.read("session_token") == nil)

    try store.removeAll()
    #expect(try store.read("unicode") == nil)
    #expect(try store.read("long") == nil)
    try store.removeAll()
}
