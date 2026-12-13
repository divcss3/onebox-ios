import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

struct AppUpdateDecodingTests {
    private struct Envelope: Decodable {
        let data: AppUpdateLink
    }

    @Test("夹具链接 JSON 能解码出 url 与 expires_at")
    func decodesFixtureLink() throws {
        let link = try Fixture.decode(Envelope.self, from: "system/ios-link.json").data
        #expect(link.url == "https://fixture.example.test/ota/FIXTURE")
        #expect(link.expiresAt == "2026-12-14T00:00:00Z")
    }
}
