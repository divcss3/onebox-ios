import Foundation

/// MarkdownLinks 决定哪些地址能成为可点的链接，并把文字里裸写的网址认出来。
enum MarkdownLinks {
    /// safeURL 只放行带主机名的 https 地址。Web 还放行 http 与 mailto，这里更严：
    /// 点开的是系统浏览器，模型写的多半是服务器上的路径或内网地址，明文的 http 没有理由让它一点就走。
    /// 相对路径、`javascript:`、`data:`、`file:` 与 `//主机` 都不是 https，一律当纯文本。
    /// 用 `URL` 解析而不是自己拆字符串：前导空白、`java&#115;cript:` 这类花样（后者 cmark 已经还原成了字母）都过不了它。
    static func safeURL(_ destination: String) -> URL? {
        guard let url = URL(string: destination), url.scheme?.lowercased() == "https",
            let host = url.host(percentEncoded: false), !host.isEmpty
        else { return nil }
        return url
    }

    /// autolink 把一段普通文字里裸写的 `https://…` 切成链接，返回的行内元素拼起来就是原文。
    /// 网址在空白、尖括号、引号与任何非 ASCII 字符处结束：中文里网址后面常紧跟全角的逗号和句号，不能把它们吞进链接；
    /// 末尾的标点与不成对的右括号也不算网址的一部分。
    static func autolink(_ text: String) -> [MarkdownInline] {
        var result: [MarkdownInline] = []
        var plainStart = text.startIndex
        var searchFrom = text.startIndex
        while let scheme = text.range(of: "https://", options: .caseInsensitive, range: searchFrom..<text.endIndex) {
            let end = urlEnd(in: text, from: scheme.upperBound)
            let address = String(text[scheme.lowerBound..<end])
            guard let url = safeURL(address) else {
                searchFrom = scheme.upperBound
                continue
            }
            if plainStart < scheme.lowerBound { result.append(.text(String(text[plainStart..<scheme.lowerBound]))) }
            result.append(.link([.text(address)], url))
            plainStart = end
            searchFrom = end
        }
        if plainStart < text.endIndex { result.append(.text(String(text[plainStart...]))) }
        return result
    }

    private static let closingPunctuation: Set<Character> = ["?", "!", ".", ",", ":", ";", "*", "_", "~", "'", "\""]
    private static let forbidden: Set<Character> = ["<", ">", "\"", "`", "\\", "{", "}", "|", "^"]

    private static func urlEnd(in text: String, from start: String.Index) -> String.Index {
        var end = start
        var opening = 0
        var closing = 0
        while end < text.endIndex, isURLCharacter(text[end]) {
            if text[end] == "(" { opening += 1 }
            if text[end] == ")" { closing += 1 }
            end = text.index(after: end)
        }
        while end > start {
            let last = text[text.index(before: end)]
            if closingPunctuation.contains(last) {
                end = text.index(before: end)
            } else if last == ")", closing > opening {
                closing -= 1
                end = text.index(before: end)
            } else {
                break
            }
        }
        return end
    }

    private static func isURLCharacter(_ character: Character) -> Bool {
        guard let ascii = character.asciiValue else { return false }
        return ascii > 0x20 && ascii < 0x7F && !forbidden.contains(character)
    }
}
