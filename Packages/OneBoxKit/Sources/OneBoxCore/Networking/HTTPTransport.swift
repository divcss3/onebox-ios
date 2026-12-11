import Foundation

/// HTTPStreamResponse 是流式响应：响应头已经到了，响应体以字节块陆续送来。
public struct HTTPStreamResponse: Sendable {
    public let response: HTTPURLResponse
    /// chunks 的每一块是网络上一次收到的字节，块的边界可能落在多字节字符或一行的中间；
    /// 消费方不再读取（任务取消或跳出循环）时传输层要放弃这次连接。
    public let chunks: AsyncThrowingStream<Data, any Error>

    public init(response: HTTPURLResponse, chunks: AsyncThrowingStream<Data, any Error>) {
        self.response = response
        self.chunks = chunks
    }
}

/// HTTPTransport 是 `APIClient` 与网络之间唯一的缝：真实实现是 `URLSessionTransport`，
/// 测试里换成 `StubTransport`，夹具模式换成按文件回应的 `FixtureTransport`。
/// 实现只管收发，不理解信封、超时与凭据——那些在 `APIClient`。
public protocol HTTPTransport: Sendable {
    /// data 发出请求，读完整个响应体后返回。
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)

    /// upload 从磁盘上的文件发出请求体（大文件上传用），读完整个响应后返回；`progress` 在 0…1 之间回调。
    func upload(
        for request: URLRequest, fromFile bodyFile: URL, progress: (@Sendable (Double) -> Void)?
    ) async throws -> (Data, HTTPURLResponse)

    /// stream 发出请求，响应头一到就返回，响应体以字节块陆续送来（事件流用）。
    /// 状态码不是 2xx 时也照常返回，由调用方读出错误信封。
    func stream(for request: URLRequest) async throws -> HTTPStreamResponse
}

extension HTTPTransport {
    /// upload 的默认实现把整个文件读进内存再走 `data`，供桩与夹具用；`URLSessionTransport` 会覆盖成真上传。
    public func upload(
        for request: URLRequest, fromFile bodyFile: URL, progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        var copy = request
        copy.httpBody = try Data(contentsOf: bodyFile)
        progress?(1.0)
        return try await data(for: copy)
    }
}
