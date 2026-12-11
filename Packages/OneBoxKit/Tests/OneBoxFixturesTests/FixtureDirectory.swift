import Foundation

/// FixtureDirectory 在临时目录里摆一份小夹具，让测试不依赖真实的 `Fixtures/` 内容；用完由 `remove()` 清掉。
struct FixtureDirectory {
    let url: URL

    /// make 把 `files`（相对路径 → 文本）写进一个新的临时目录。
    static func make(_ files: [String: String]) throws -> FixtureDirectory {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("onebox-fixtures-\(UUID().uuidString)", isDirectory: true)
        for (name, text) in files {
            let file = root.appendingPathComponent(name)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
        return FixtureDirectory(url: root)
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
