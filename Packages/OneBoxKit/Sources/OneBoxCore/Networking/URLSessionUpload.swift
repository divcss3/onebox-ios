import Foundation

/// UploadProgressHandler 接住 `URLSessionTaskDelegate` 的上传进度，转成 0…1 的回调。
final class UploadProgressHandler: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let onProgress: (@Sendable (Double) -> Void)?

    init(onProgress: (@Sendable (Double) -> Void)?) {
        self.onProgress = onProgress
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64, totalBytesExpectedToSend: Int64
    ) {
        guard totalBytesExpectedToSend > 0, let onProgress else { return }
        onProgress(Double(totalBytesSent) / Double(totalBytesExpectedToSend))
    }
}

extension URLSessionTransport {
    /// upload 走系统的 `upload(fromFile:)`，不把请求体读进内存。
    public func upload(
        for request: URLRequest, fromFile bodyFile: URL, progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        let handler = UploadProgressHandler(onProgress: progress)
        let uploadSession = URLSession(configuration: configuration, delegate: handler, delegateQueue: nil)
        defer { uploadSession.invalidateAndCancel() }
        let (data, response) = try await uploadSession.upload(for: request, fromFile: bodyFile)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}
