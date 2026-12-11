import Foundation

/// Fixture 读 `frontend/iOS/Fixtures/` 下的夹具文件：Web 与 iOS 两端共用的一份「服务器长什么样」的样本，
/// 模型解码测试读它，夹具模式也回放它。
/// 位置靠本文件自己在源码树里的路径推算：模拟器与主机共用文件系统，所以测试进程能直接读源码树里的文件。
public enum Fixture {
    /// FixtureError 说明夹具为什么读不到。
    public enum FixtureError: Error, CustomStringConvertible {
        case rootNotFound(from: String)
        case missing(String)

        public var description: String {
            switch self {
            case .rootNotFound(let path): "找不到夹具目录 Fixtures（从 \(path) 往上找）"
            case .missing(let path): "夹具文件不存在：\(path)"
            }
        }
    }

    /// root 是夹具目录，即 `frontend/iOS/Fixtures`。
    public static func root() throws -> URL {
        let start = URL(fileURLWithPath: "\(#filePath)").deletingLastPathComponent()
        var directory = start
        // 本文件在 `frontend/iOS/Packages/OneBoxKit/Sources/OneBoxTestSupport/` 下，往上不会超过十层。
        for _ in 0..<10 {
            let candidate = directory.appendingPathComponent(OneBoxTestSupport.fixturesFolderName, isDirectory: true)
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory), isDirectory.boolValue
            {
                return candidate
            }
            directory.deleteLastPathComponent()
        }
        throw FixtureError.rootNotFound(from: start.path)
    }

    /// url 是夹具文件的位置，`relativePath` 相对于夹具目录，如 `vitals/stream.sse`。
    public static func url(_ relativePath: String) throws -> URL {
        try root().appendingPathComponent(relativePath)
    }

    /// data 读夹具文件的全部字节。
    public static func data(_ relativePath: String) throws -> Data {
        let location = try url(relativePath)
        guard FileManager.default.fileExists(atPath: location.path) else {
            throw FixtureError.missing(relativePath)
        }
        return try Data(contentsOf: location)
    }

    /// decode 把夹具文件按 JSON 解码成模型；模型自己写 `CodingKeys`，这里不做任何键名转换。
    public static func decode<Value: Decodable>(_ type: Value.Type = Value.self, from relativePath: String) throws
        -> Value
    {
        try JSONDecoder().decode(type, from: data(relativePath))
    }
}
