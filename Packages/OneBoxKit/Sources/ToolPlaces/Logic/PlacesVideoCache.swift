import Foundation

/// PlacesVideoCache 管视频下载到本机临时目录里的那几个文件：播放器要从本地文件放，拖进度才不用再下载，
/// 同一段视频再看一次也不用再等。只留最近的几段，免得看几十段视频把临时目录塞满；系统本来也会自己清理临时目录。
struct PlacesVideoCache: Sendable {
    /// maxFiles 是最多留几段：展示视频是 1080p 的 HEVC，一段几十 MB。
    static let maxFiles = 3

    let directory: URL

    init(
        directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent(
            "places-video", isDirectory: true)
    ) {
        self.directory = directory
    }

    /// url 是这一段视频该落在哪：文件名带着修订号，库里换了文件就不会读到旧的。
    func url(for item: MediaItem) -> URL {
        directory.appendingPathComponent("\(item.id)-\(item.revision).mp4")
    }

    /// existing 是这一段视频已经下载好的文件；没有（或是个空文件）就是 nil。取用时顺手更新修改时间，让它排到「最近」。
    func existing(for item: MediaItem) -> URL? {
        let url = url(for: item)
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size > 0 else { return nil }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return url
    }

    /// store 把下载好的整段视频落盘，并清掉超出 `maxFiles` 的旧文件。
    func store(_ data: Data, for item: MediaItem) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = url(for: item)
        try data.write(to: url, options: .atomic)
        trim(keeping: url)
        return url
    }

    private func trim(keeping keep: URL) {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let newestFirst =
            files
            .map { file in
                (
                    file,
                    (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                        ?? .distantPast
                )
            }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
        for stale in newestFirst.dropFirst(Self.maxFiles) where stale != keep {
            try? FileManager.default.removeItem(at: stale)
        }
    }
}
