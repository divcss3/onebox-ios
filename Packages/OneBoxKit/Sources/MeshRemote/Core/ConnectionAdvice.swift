import Foundation

/// Turns a connection failure into something the user can act on.
/// The raw URLError text ("The operation couldn't be completed") says nothing
/// about which setup field is wrong, which is exactly where a first-time user
/// gives up. Each case here names the likely cause and the fix.
enum ConnectionAdvice {
    static func message(for error: Error, profile: ServerProfile) -> String {
        if let mesh = error as? MeshError {
            switch mesh {
            case .authFailed(let message):
                return message
            case .credentialsRejected:
                return "用户名或密码无效。"
            case .twoFactorRequired:
                return "此账户需要双重验证码。请在编辑服务器时输入当前验证码后再连接。"
            case .badServerAddress:
                return "服务器地址无效。请使用 host.example.com 或 host.example.com:8443 的形式。"
            case .timeout(let what):
                return "等待\(what)超时。服务器可能繁忙，或当前网络无法到达服务器。"
            case .relayFailed(let message):
                return message
            case .notConnected:
                return "连接在完成前已断开，请重试。"
            }
        }

        let host = profile.host.isEmpty ? "服务器" : profile.host
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain else { return error.localizedDescription }

        switch nsError.code {
        case NSURLErrorServerCertificateUntrusted,
             NSURLErrorServerCertificateHasBadDate,
             NSURLErrorServerCertificateHasUnknownRoot,
             NSURLErrorServerCertificateNotYetValid,
             NSURLErrorSecureConnectionFailed:
            return profile.allowSelfSigned
                ? "服务器证书被拒绝。请检查输入的地址与证书上的地址是否一致。"
                : "服务器证书不受信任。如果这是你自建的、使用自签名证书的服务器，请编辑服务器并开启“允许自签名证书”。"
        case NSURLErrorCannotFindHost:
            return "找不到 \(host)。请检查地址是否有拼写错误。"
        case NSURLErrorCannotConnectToHost:
            return "无法连接到 \(host)。请检查端口、服务器是否正在运行，以及当前网络是否能到达该服务器。"
        case NSURLErrorTimedOut:
            return "\(host) 没有响应。如果该服务器只能在家用网络访问，请先加入该网络或连接 VPN。"
        case NSURLErrorNotConnectedToInternet:
            return "此设备未连接互联网。"
        case NSURLErrorNetworkConnectionLost:
            return "网络连接已断开，请重试。"
        case NSURLErrorBadURL, NSURLErrorUnsupportedURL:
            return "服务器地址无效。请使用 host.example.com 或 host.example.com:8443 的形式。"
        default:
            return error.localizedDescription
        }
    }
}
