import Foundation

/// ServerAddress 是 OneBox 服务器的地址：协议、主机与可选的端口，没有路径。
///
/// `URLComponents` 对输入很宽松（空主机、越界的端口、中文主机、路径里的空格都放行），所以这里自己再校验一遍，
/// 并把主机统一写成小写：同一个服务器的不同写法比较起来相等。
public struct ServerAddress: Sendable, Equatable, Hashable, CustomStringConvertible {
    /// url 是规整后的地址，形如 `https://box.example.test` 或 `http://192.0.2.7:18080`，不带结尾斜杠。
    public let url: URL
    /// host 是小写的主机，IPv6 带方括号；界面上只显示它。
    public let host: String

    /// init 接受用户手写的地址：没写协议当作 `https`；带路径、查询串、片段或用户名的一律不认。
    public init?(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let components = URLComponents(string: candidate),
            components.path.isEmpty || components.path == "/",
            components.query == nil, components.fragment == nil
        else { return nil }
        self.init(origin: components)
    }

    /// init 只取已解析的链接里的协议、主机与端口；路径、查询串与片段由调用方决定怎么处理。
    init?(origin components: URLComponents) {
        guard let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
            let host = components.host?.lowercased(), Self.isValidHost(host),
            components.user == nil, components.password == nil
        else { return nil }
        if let port = components.port, !(1...65_535).contains(port) { return nil }
        var origin = URLComponents()
        origin.scheme = scheme
        origin.host = host
        origin.port = components.port
        guard let url = origin.url else { return nil }
        self.url = url
        self.host = host
    }

    /// isValidHost 只放行 ASCII 的主机名（字母、数字、点、短横线、下划线）、IPv4 与带方括号的 IPv6。
    /// 中文域名请填它的 punycode 形式：这里宁可拒绝，也不把看不清的字符交给网络层。
    private static func isValidHost(_ host: String) -> Bool {
        if host.hasPrefix("[") {
            guard host.hasSuffix("]"), host.count > 2 else { return false }
            return host.dropFirst().dropLast().utf8.allSatisfy {
                ($0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9"))
                    || ($0 >= UInt8(ascii: "a") && $0 <= UInt8(ascii: "f"))
                    || $0 == UInt8(ascii: ":") || $0 == UInt8(ascii: ".")
            }
        }
        return !host.isEmpty
            && host.utf8.allSatisfy {
                ($0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9"))
                    || ($0 >= UInt8(ascii: "a") && $0 <= UInt8(ascii: "z"))
                    || $0 == UInt8(ascii: ".") || $0 == UInt8(ascii: "-") || $0 == UInt8(ascii: "_")
            }
    }

    public var description: String { url.absoluteString }

    /// endpoint 是服务器上某个路径的完整地址；`path` 以 `/` 开头，写已经百分号编码的形式。
    func endpoint(_ path: String) -> URL? {
        guard path.hasPrefix("/"), var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.percentEncodedPath = path
        return components.url
    }
}
