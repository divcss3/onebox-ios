import Foundation
import OneBoxCore

/// PublicFileURL 拼出任何人都能打开的 `/file/<名字>` 地址，与 Web `publicUrl.ts` 同口径。
public enum PublicFileURL {
    /// make 拼公开链接；`download` 为真时加 `?download=1`。
    public static func make(server: ServerAddress, name: String, download: Bool = false) -> URL? {
        var path = "/file/\(name)"
        if download { path += "?download=1" }
        return URL(string: path, relativeTo: server.url)?.absoluteURL
    }
}
