import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

struct AppUpdateServiceTests {
    @Test("安装链接走 POST /api/system/ios/link")
    func postsLinkEndpoint() async throws {
        let harness = APIHarness()
        harness.transport.stub(
            "POST", "/api/system/ios/link",
            .ok(["url": "https://example.test/ota/x", "expires_at": "2026-12-14T00:00:00Z"]))
        let link = try await AppUpdateService(api: harness.api).installLink()
        #expect(link.url == "https://example.test/ota/x")
        #expect(harness.transport.requests("POST", "/api/system/ios/link").count == 1)
    }
}
