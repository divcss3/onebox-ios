import CoreGraphics
import Foundation
import ImageIO
import OneBoxDesign
import OneBoxTestSupport
import Testing
import UIKit
import UniformTypeIdentifiers

@testable import ToolV2ex

@MainActor
private func scratchDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(
        "v2ex-external-tests-\(UUID().uuidString)", isDirectory: true)
}

@MainActor
private func removeScratchDirectory(_ directory: URL) {
    try? FileManager.default.removeItem(at: directory)
}

@MainActor
private func makeLoader(
    _ net: StubNetwork, directory: URL, maxFileBytes: Int = V2exExternalImageLoader.maxFileBytes,
    memoryLimit: Int = V2exExternalImageLoader.memoryCostLimit,
    diskLimit: Int = V2exExternalImageLoader.diskCostLimit,
    maxConcurrentDownloads: Int = V2exExternalImageLoader.maxConcurrentDownloads
) -> V2exExternalImageLoader {
    V2exExternalImageLoader(
        configuration: net.configuration(), cacheDirectory: directory, maxFileBytes: maxFileBytes,
        memoryLimit: memoryLimit, diskLimit: diskLimit, maxConcurrentDownloads: maxConcurrentDownloads)
}

@MainActor
private func solidCGImage(width: Int, height: Int, color: UIColor) throws -> CGImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
        color.setFill()
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    }
    return try #require(image.cgImage)
}

@MainActor
private func imageData(
    width: Int, height: Int, color: UIColor = UIColor(Token.accent), type: UTType = .png
) throws -> Data {
    let cgImage = try solidCGImage(width: width, height: height, color: color)
    return try encode([cgImage], type: type)
}

@MainActor
private func encode(_ images: [CGImage], type: UTType) throws -> Data {
    let output = NSMutableData()
    let destination = try #require(
        CGImageDestinationCreateWithData(output, type.identifier as CFString, images.count, nil))
    for image in images {
        var properties: [CFString: Any] = [:]
        if type == .gif {
            properties[kCGImagePropertyGIFDictionary] = [kCGImagePropertyGIFDelayTime: 0.1]
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    }
    #expect(CGImageDestinationFinalize(destination))
    return output as Data
}

private func imageSourceSize(_ data: Data) -> (width: Int, height: Int)? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
        let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
        let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
    else { return nil }
    return (width, height)
}

private func centerColor(_ image: CGImage) -> (red: Double, green: Double, blue: Double) {
    var pixel = [UInt8](repeating: 0, count: 4)
    guard
        let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return (0, 0, 0) }
    context.interpolationQuality = .none
    context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return (Double(pixel[0]) / 255, Double(pixel[1]) / 255, Double(pixel[2]) / 255)
}

private func loadError(_ loader: V2exExternalImageLoader, _ url: URL, maxPixel: Int = 100) async -> Error? {
    do {
        _ = try await loader.image(for: url, maxPixel: maxPixel)
        return nil
    } catch {
        return error
    }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct V2exExternalImageLoaderTests {
    @Test("外链图片下载到临时文件、下采样后显示；内存与磁盘都只缓存在下采样后的图，第二次不再请求")
    func loadsDownsampledImageAndCaches() async throws {
        let net = StubNetwork()
        let directory = scratchDirectory()
        defer { removeScratchDirectory(directory) }
        let source = try imageData(width: 800, height: 400)
        net.reply(
            .init(status: 200, headers: ["Content-Type": "image/png"], chunks: [source]))
        let loader = makeLoader(net, directory: directory)
        let url = net.url("/photo.png")

        let image = try await loader.image(for: url, maxPixel: 200)
        let cgImage = try #require(image.cgImage)
        #expect(cgImage.width == 200)
        #expect(cgImage.height == 100)
        #expect(net.received.count == 1)
        let sent = try #require(net.received.first)
        #expect(sent.method == "GET")
        #expect(sent.path == "/photo.png")

        // 第二次走内存缓存，不再发请求。
        _ = try await loader.image(for: url, maxPixel: 200)
        #expect(net.received.count == 1)
        #expect(loader.cachedImage(for: url, maxPixel: 200) != nil)
        #expect(loader.cachedImage(for: url, maxPixel: 400) == nil)

        // 换一个加载器但共用磁盘缓存：仍不发请求，且磁盘里存的是下采样后的尺寸。
        let second = makeLoader(net, directory: directory)
        let fromDisk = try await second.image(for: url, maxPixel: 200)
        #expect(fromDisk.cgImage?.width == 200)
        #expect(net.received.count == 1)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        #expect(files.count == 1)
        let name = files[0].lastPathComponent
        #expect(name.count == 64)
        #expect(!name.contains("photo"))
        #expect(!name.contains("stub-"))
        let diskData = try Data(contentsOf: files[0])
        let diskSize = try #require(imageSourceSize(diskData))
        #expect(diskSize.width == 200)
        #expect(diskSize.height == 100)
    }

    @Test("小图不放大")
    func smallImageIsNotUpscaled() async throws {
        let net = StubNetwork()
        let directory = scratchDirectory()
        defer { removeScratchDirectory(directory) }
        net.reply(.init(status: 200, chunks: [try imageData(width: 96, height: 48)]))
        let loader = makeLoader(net, directory: directory)
        let image = try await loader.image(for: net.url("/small.png"), maxPixel: 1200)
        #expect(image.cgImage?.width == 96)
        #expect(image.cgImage?.height == 48)
    }

    @Test("尺寸按屏幕宽度与倍率算，最长边封顶 1200；大小、内存与并发常量钉住")
    func sizingAndLimits() {
        #expect(V2exImageSizing.maxPixelDimension == 1200)
        #expect(V2exImageSizing.maxPixelSize(screenWidth: 393, scale: 3) == 1179)
        #expect(V2exImageSizing.maxPixelSize(screenWidth: 430, scale: 3) == 1200)
        #expect(V2exImageSizing.maxPixelSize(screenWidth: 430, scale: 2) == 860)
        #expect(V2exImageSizing.maxPixelSize(screenWidth: 0, scale: 3) == 1)
        #expect(V2exExternalImageLoader.maxFileBytes == 10 * 1024 * 1024)
        #expect(V2exExternalImageLoader.memoryCostLimit == 32 * 1024 * 1024)
        #expect(V2exExternalImageLoader.diskCostLimit == 64 * 1024 * 1024)
        #expect(V2exExternalImageLoader.maxConcurrentDownloads == 2)
        #expect(V2exExternalImageLoader.requestTimeout == 15)
        #expect(V2exExternalImageLoader.resourceTimeout == 30)
        let directory = scratchDirectory()
        defer { removeScratchDirectory(directory) }
        let loader = makeLoader(StubNetwork(), directory: directory)
        #expect(loader.memoryCacheTotalCostLimit == 32 * 1024 * 1024)
    }

    @Test("独立普通 URLSession：关掉 Cookie/缓存、设超时，请求不带授权头与 Cookie")
    func isolatedSessionCarriesNoCredentials() async throws {
        let net = StubNetwork()
        let cookie = try #require(
            HTTPCookie(properties: [
                .domain: net.host, .path: "/", .name: "sid", .value: "FixtureCookie_0000000001", .secure: "TRUE",
            ]))
        HTTPCookieStorage.shared.setCookie(cookie)
        defer { HTTPCookieStorage.shared.deleteCookie(cookie) }
        let directory = scratchDirectory()
        defer { removeScratchDirectory(directory) }
        net.reply(.init(status: 200, chunks: [try imageData(width: 80, height: 40)]))
        let loader = V2exExternalImageLoader(
            configuration: net.configuration(base: .default), cacheDirectory: directory)
        _ = try await loader.image(for: net.url("/a.png"), maxPixel: 40)

        let configuration = loader.configuration
        #expect(configuration.httpCookieStorage == nil)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.httpCookieAcceptPolicy == .never)
        #expect(configuration.urlCache == nil)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
        #expect(!configuration.waitsForConnectivity)
        #expect(configuration.timeoutIntervalForRequest == V2exExternalImageLoader.requestTimeout)
        #expect(configuration.timeoutIntervalForResource == V2exExternalImageLoader.resourceTimeout)
        let sent = try #require(net.received.first)
        #expect(sent.header("Cookie") == nil)
        #expect(sent.header("Authorization") == nil)
        #expect(sent.header("X-Gate-Token") == nil)
    }

    @Test("只允许 https 外链：http 与 V2EX 域名直接拒绝，不发请求")
    func rejectsNonDirectURLs() async throws {
        let net = StubNetwork()
        let directory = scratchDirectory()
        defer { removeScratchDirectory(directory) }
        let loader = makeLoader(net, directory: directory)
        let insecure = URL(string: "http://example.test/a.png")!
        let v2ex = URL(string: "https://cdn.v2ex.com/a.png")!
        #expect(await loadError(loader, insecure) as? V2exExternalImageError == .invalidURL)
        #expect(await loadError(loader, v2ex) as? V2exExternalImageError == .invalidURL)
        #expect(net.received.isEmpty)
    }

    @Test("状态码非 2xx、非 HTTP 响应、空内容都算失败")
    func statusFailures() async throws {
        let net = StubNetwork()
        let directory = scratchDirectory()
        defer { removeScratchDirectory(directory) }
        net.reply(.text("not found", status: 404))
        net.reply(.text("server error", status: 502))
        net.reply(StubNetwork.Reply(chunks: [Data("x".utf8)], isHTTP: false))
        let loader = makeLoader(net, directory: directory)
        #expect(await loadError(loader, net.url("/404.png")) as? V2exExternalImageError == .badStatus(404))
        #expect(await loadError(loader, net.url("/502.png")) as? V2exExternalImageError == .badStatus(502))
        #expect(await loadError(loader, net.url("/nonhttp")) as? V2exExternalImageError == .downloadFailed)
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        #expect(files.isEmpty)
    }

    @Test("超过单张文件大小上限时取消下载并报 tooLarge，不写缓存")
    func rejectsOversizedDownload() async throws {
        let net = StubNetwork()
        let directory = scratchDirectory()
        defer { removeScratchDirectory(directory) }
        let source = try imageData(width: 400, height: 300)
        #expect(source.count > 32)
        net.reply(.init(status: 200, headers: ["Content-Type": "image/png"], chunks: [source]))
        let loader = makeLoader(net, directory: directory, maxFileBytes: 32)
        #expect(await loadError(loader, net.url("/big.png")) as? V2exExternalImageError == .tooLarge)
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        #expect(files.isEmpty)
    }

    @Test("SVG 等解不出的内容按失败处理")
    func svgIsRejected() async throws {
        let net = StubNetwork()
        let directory = scratchDirectory()
        defer { removeScratchDirectory(directory) }
        let svg = Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\"></svg>".utf8)
        net.reply(.init(status: 200, headers: ["Content-Type": "image/svg+xml"], chunks: [svg]))
        let loader = makeLoader(net, directory: directory)
        #expect(await loadError(loader, net.url("/a.svg")) as? V2exExternalImageError == .decodeFailed)
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        #expect(files.isEmpty)
    }

    @Test("GIF 只显示第一帧")
    func gifUsesFirstFrame() async throws {
        let net = StubNetwork()
        let directory = scratchDirectory()
        defer { removeScratchDirectory(directory) }
        let red = try solidCGImage(width: 200, height: 120, color: UIColor(Token.danger))
        let blue = try solidCGImage(width: 200, height: 120, color: UIColor(Token.accent))
        let gif = try encode([red, blue], type: .gif)
        net.reply(.init(status: 200, headers: ["Content-Type": "image/gif"], chunks: [gif]))
        let loader = makeLoader(net, directory: directory)
        let image = try await loader.image(for: net.url("/anim.gif"), maxPixel: 100)
        let cgImage = try #require(image.cgImage)
        #expect(cgImage.width == 100)
        #expect(cgImage.height == 60)
        let color = centerColor(cgImage)
        #expect(color.red > color.blue, "GIF 应取红色第一帧而不是蓝色第二帧：\(color)")
    }

    @Test("下载在途被取消时抛 CancellationError，不写缓存")
    func cancellationCancelsDownload() async throws {
        let net = StubNetwork()
        let directory = scratchDirectory()
        defer { removeScratchDirectory(directory) }
        net.reply(.init(chunks: [], ending: .hold))
        let loader = makeLoader(net, directory: directory)
        let task = Task { await loadError(loader, net.url("/slow.png")) }
        #expect(await eventually { net.received.count == 1 })
        task.cancel()
        let error = await task.value
        #expect(error is CancellationError)
        #expect(await eventually { net.abandoned >= 1 })
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        #expect(files.isEmpty)
    }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct V2exExternalImageCacheTests {
    @Test("缓存键是地址与尺寸的 SHA-256 摘要，不含完整 URL")
    func cacheKeyHashesURL() {
        let url = URL(string: "https://example.test/secret-path.png")!
        let key = V2exExternalImageLoader.cacheKey(for: url, maxPixel: 800)
        #expect(key.count == 64)
        #expect(!key.contains("example"))
        #expect(!key.contains("secret"))
        #expect(key != V2exExternalImageLoader.cacheKey(for: url, maxPixel: 400))
    }

    @Test("磁盘缓存超过总量上限时删掉最旧的文件")
    func diskCacheTrimsOldest() async throws {
        let directory = scratchDirectory()
        defer { removeScratchDirectory(directory) }
        let cache = V2exExternalImageDiskCache(directory: directory, limitBytes: 10)
        await cache.store(Data(repeating: 1, count: 8), for: "old")
        let old = directory.appendingPathComponent("old")
        #expect(FileManager.default.fileExists(atPath: old.path))
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1000)], ofItemAtPath: old.path)
        await cache.store(Data(repeating: 2, count: 8), for: "new")
        #expect(!FileManager.default.fileExists(atPath: old.path))
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("new").path))
        #expect(await cache.data(for: "new") == Data(repeating: 2, count: 8))
    }

    @Test("并发上限为 2：第三个排队，释放名额后才继续；排队中取消抛 CancellationError")
    func limiterEnforcesConcurrency() async throws {
        let limiter = V2exDownloadLimiter(limit: 2)
        try await limiter.acquire()
        try await limiter.acquire()
        let third = Task { () -> Bool in
            do {
                try await limiter.acquire()
                return true
            } catch {
                return false
            }
        }
        #expect(await eventually { await limiter.waitingCount() == 1 })
        #expect(await limiter.waitingCount() == 1)
        await limiter.release()
        #expect(await third.value)
        await limiter.release()
        await limiter.release()

        try await limiter.acquire()
        try await limiter.acquire()
        let queued = Task { () -> Bool in
            do {
                try await limiter.acquire()
                return true
            } catch is CancellationError {
                return false
            } catch {
                return true
            }
        }
        #expect(await eventually { await limiter.waitingCount() == 1 })
        queued.cancel()
        #expect(await queued.value == false)
        #expect(await limiter.waitingCount() == 0)
        await limiter.release()
        await limiter.release()
    }
}
