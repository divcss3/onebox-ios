#if DEBUG
    import Foundation
    import OneBoxShell
    import SwiftUI
    import ToolV2ex

    /// FixtureV2exImages 让夹具模式里的 V2EX 外链图片不碰真实网络：`pic.png` 回夹具里的一张图，
    /// `missing.png` 回 404，详情页因此能同时看到自动直连的图和失败回退的链接。只在 Debug 里存在。
    enum FixtureV2exImages {
        /// install 给 V2EX 的根视图换上夹具外链加载器；别的应用原样返回。
        static func install(on descriptor: ToolDescriptor) -> ToolDescriptor {
            guard descriptor.meta.id == "v2ex" else { return descriptor }
            let makeRoot = descriptor.makeRoot
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
                "v2ex-external-fixture-\(UUID().uuidString)", isDirectory: true)
            return ToolDescriptor(
                meta: descriptor.meta,
                makeRoot: {
                    let configuration = URLSessionConfiguration.ephemeral
                    configuration.protocolClasses = [FixtureExternalImageURLProtocol.self]
                    let loader = V2exExternalImageLoader(configuration: configuration, cacheDirectory: directory)
                    return AnyView(
                        makeRoot()
                            .environment(\.v2exExternalImageOverrides, V2exExternalImageOverrides(loader: loader)))
                })
        }
    }

    /// FixtureExternalImageURLProtocol 接住夹具模式里的外链图片下载：只放行夹具的 example.test，
    /// 其他主机立即失败，绝不从测试机访问真实网络。
    final class FixtureExternalImageURLProtocol: URLProtocol {
        static let imagePath = "v2ex/external.png"

        override class func canInit(with request: URLRequest) -> Bool {
            request.url?.scheme?.lowercased() == "https"
        }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            guard let url = request.url else {
                client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                return
            }
            guard url.host == "example.test" else {
                client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
                return
            }
            if url.lastPathComponent.contains("missing") {
                let response = HTTPURLResponse(
                    url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/plain"])!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data())
                client?.urlProtocolDidFinishLoading(self)
                return
            }
            guard let root = Bundle.main.url(forResource: "Fixtures", withExtension: nil),
                let data = try? Data(contentsOf: root.appending(path: Self.imagePath))
            else {
                client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist))
                return
            }
            let response = HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "image/png", "Content-Length": "\(data.count)"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }

        override func stopLoading() {}
    }
#endif
