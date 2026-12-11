#if DEBUG
    import OneBoxCore
    import OneBoxDesign
    import SwiftUI
    import UIKit

    /// GalleryTransport 只给陈列页用：`/api/gallery/ok.png` 回一张现画的图，其余路径一律 404，
    /// 这样 `RemoteImage` 的成功与失败两种样子都不用连服务器就能看到。
    struct GalleryTransport: HTTPTransport {
        static let okPath = "/api/gallery/ok.png"

        func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            guard let url = request.url else { throw URLError(.badURL) }
            let found = url.path == Self.okPath
            guard
                let response = HTTPURLResponse(
                    url: url, statusCode: found ? 200 : 404, httpVersion: "HTTP/1.1", headerFields: nil)
            else { throw URLError(.badServerResponse) }
            return (found ? GalleryImage.png() : Data(), response)
        }

        func stream(for request: URLRequest) async throws -> HTTPStreamResponse {
            throw URLError(.unsupportedURL)
        }
    }

    /// GalleryCredentials 不带任何令牌：陈列页不连真实服务器。
    struct GalleryCredentials: CredentialSource {
        func gateToken() async -> String? { nil }
        func sessionToken() async -> String? { nil }
        func store(renewedGateToken token: String) async {}
    }

    /// GalleryImage 现画一张只有 Token 颜色的小图，当作服务器上的图片。
    enum GalleryImage {
        static func png() -> Data {
            let size = CGSize(width: 96, height: 96)
            let renderer = UIGraphicsImageRenderer(size: size)
            return renderer.pngData { context in
                UIColor(Token.accent).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                UIColor(Token.fundSp500).setFill()
                context.cgContext.fillEllipse(in: CGRect(x: 18, y: 18, width: 60, height: 60))
                UIColor(Token.emaFast).setFill()
                context.cgContext.fillEllipse(in: CGRect(x: 38, y: 38, width: 20, height: 20))
            }
        }
    }

    /// GalleryNeverClock 是一个永远睡不醒的时钟，只给陈列页的 `ToastCenter` 用：提示不会自己消失，
    /// 界面测试点完三个按钮再截图、再点叉，都不用赶在 4 秒之内（点按在慢的时候要好几秒）。
    struct GalleryNeverClock: Clock {
        typealias Instant = ContinuousClock.Instant

        private let base = ContinuousClock()

        var now: Instant { base.now }
        var minimumResolution: Duration { base.minimumResolution }

        func sleep(until deadline: Instant, tolerance: Duration?) async throws {
            while true { try await base.sleep(for: .seconds(3600)) }
        }
    }

    extension ToolContext {
        /// gallery 是陈列页用的上下文：假的服务器地址、假的身份，网络走 `GalleryTransport`。
        @MainActor
        static func gallery(toasts: ToastCenter) -> ToolContext {
            guard let address = ServerAddress("https://box.example.test") else {
                preconditionFailure("陈列页的服务器地址是固定的字面量，必须能解析")
            }
            let api = APIClient(
                baseURL: address.url, transport: GalleryTransport(), credentials: GalleryCredentials(),
                log: NoRequestLog())
            return ToolContext(
                api: api, identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
                server: ServerInfo(address: address), tools: [], toasts: toasts)
        }
    }
#endif
