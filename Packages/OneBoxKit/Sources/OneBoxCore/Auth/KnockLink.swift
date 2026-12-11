import Foundation

/// KnockLinkError 是一条敲门链接没能解出来的原因。
public enum KnockLinkError: Error, Sendable, Equatable {
    /// empty 是什么都没粘贴。
    case empty
    /// notALink 是根本不是一个合法的网址。
    case notALink
    /// unsupportedScheme 是没有协议，或协议不是 http / https。
    case unsupportedScheme
    /// noHost 是没有主机，或主机写得不合规矩。
    case noHost
    /// hasCredentials 是链接里带了用户名或密码：敲门链接里不该再混进别的秘密。
    case hasCredentials
    /// noSecret 是地址后面没有口令。
    case noSecret
    /// badPath 是路径多于一段：敲门链接的形状是 `协议://主机/口令`。
    case badPath
    /// badSecret 是口令的长度或字符不对。
    case badSecret

    /// message 是对用户说的话，从不带出链接里的任何内容。
    public var message: String {
        switch self {
        case .empty: "请先粘贴敲门链接"
        case .badSecret: "链接里的口令不对：口令是 \(GateSecret.length) 位的字母、数字、下划线或短横线"
        case .notALink, .unsupportedScheme, .noHost, .hasCredentials, .noSecret, .badPath:
            "这不是有效的敲门链接，应当形如 https://你的域名/口令"
        }
    }
}

/// KnockLink 是用户粘贴进连接界面的「敲门链接」解出来的结果：`https://<域名>[:端口]/<24 位口令>`。
/// 结尾斜杠、查询串与片段都忽略；`http` 也解析，能不能连由系统的传输安全策略决定。
///
/// 口令包在 `GateSecret` 里，所以整条链接被打印、插值或 `dump` 时都不会露出它。
public struct KnockLink: Sendable, Equatable, CustomStringConvertible {
    public let server: ServerAddress
    public let secret: GateSecret

    /// parse 解一条链接；首尾的空白（聊天软件里粘贴常常带着）先去掉。
    public static func parse(_ text: String) throws(KnockLinkError) -> KnockLink {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw .empty }
        guard let components = URLComponents(string: trimmed) else { throw .notALink }
        guard let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw .unsupportedScheme
        }
        guard components.host?.isEmpty == false else { throw .noHost }
        guard components.user == nil, components.password == nil else { throw .hasCredentials }
        // 主机里有看不清的字符、端口越界，同样算「没有主机」：它们都说明这个地址连不上。
        guard let server = ServerAddress(origin: components) else { throw .noHost }

        // 用没解码的路径：口令里不允许任何百分号编码，`%2F` 也不能被还原成斜杠后当成多一段。
        let path = components.percentEncodedPath
        guard path != "", path != "/" else { throw .noSecret }
        var segment = path.dropFirst()
        if segment.hasSuffix("/") { segment = segment.dropLast() }
        guard !segment.contains("/") else { throw .badPath }
        guard let secret = GateSecret(String(segment)) else { throw .badSecret }
        return KnockLink(server: server, secret: secret)
    }

    public var description: String { "KnockLink(server: \(server), secret: \(secret))" }
}
