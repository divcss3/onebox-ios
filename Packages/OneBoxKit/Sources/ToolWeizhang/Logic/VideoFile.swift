import Foundation

/// VideoFile 是要上传的视频：名字、大小、修改时间，以及按字节范围读出一片。
/// 上传引擎只认这个协议：测试里用内存里的假文件，不碰磁盘。
public protocol VideoFile: Sendable {
    var name: String { get }
    var size: Int64 { get }
    /// lastModified 是修改时间，毫秒时间戳；服务器靠它与名字、大小认出「同一个文件」。
    var lastModified: Int64 { get }
    /// read 读出 `[offset, offset + length)`；文件不够长时返回读到的那部分，由服务器核对大小。
    func read(offset: Int64, length: Int) async throws -> Data
}

/// PickedVideo 是用户选好、已经落在本 App 临时目录里的一段视频。
/// 它是选择的结果而不是原文件：相册里选的视频由系统导出成临时文件、「文件」里选的先拷进来，之后分片上传、取首帧都读这一份。
public struct PickedVideo: Sendable, Equatable {
    public let url: URL
    public let name: String
    public let size: Int64
    public let lastModified: Int64

    public init(url: URL, name: String, size: Int64, lastModified: Int64) {
        self.url = url
        self.name = name
        self.size = size
        self.lastModified = lastModified
    }

    /// init 读出临时文件的大小；`modified` 要传原文件的修改时间，而不是拷贝出来的这份的：
    /// 同一个文件再选一次时，服务器要靠不变的修改时间认出它、接着传。拿不到时用现在。
    public init(copy url: URL, name: String, modified: Date?) throws {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        self.init(
            url: url, name: name, size: Int64(size),
            lastModified: Int64(((modified ?? Date()).timeIntervalSince1970 * 1000).rounded()))
    }
}

/// LocalVideoFile 是磁盘上的一段视频：每次读一片都单独打开文件，并发的几片互不干扰，也不会把整个文件读进内存。
public struct LocalVideoFile: VideoFile {
    public let video: PickedVideo

    public init(_ video: PickedVideo) { self.video = video }

    public var name: String { video.name }
    public var size: Int64 { video.size }
    public var lastModified: Int64 { video.lastModified }

    public func read(offset: Int64, length: Int) async throws -> Data {
        let handle = try FileHandle(forReadingFrom: video.url)
        defer { try? handle.close() }
        try handle.seek(toOffset: UInt64(max(0, offset)))
        return try handle.read(upToCount: length) ?? Data()
    }
}

/// TempVideoStore 管视频在临时目录里的落脚处：每段视频一个自己的子目录，同名的不会互相覆盖，清理时整个目录一起删。
public enum TempVideoStore {
    static let directoryPrefix = "weizhang-video-"

    /// adopt 把别处的文件放进自己的子目录。`move` 为真时是搬而不是拷：相册导出的临时文件本来就是给我们的，
    /// 一段视频动辄几百 MB，多拷一份既慢又占一倍的空间；原文件还在别人手里（「文件」里选的）就必须拷。
    public static func adopt(
        _ source: URL, as name: String, move: Bool, in root: URL = FileManager.default.temporaryDirectory
    ) throws -> URL {
        let directory = root.appendingPathComponent(directoryPrefix + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(name)
        if move {
            do {
                try FileManager.default.moveItem(at: source, to: destination)
                return destination
            } catch {
                // 搬不动（跨卷、没有删除权限）就退回拷贝，不让一次选择因此失败。
            }
        }
        try FileManager.default.copyItem(at: source, to: destination)
        return destination
    }

    /// store 把内存里的一段视频（从服务器下载来的）写进自己的子目录：播放器只认文件地址，不认一块内存。
    /// 写不下时不留下空目录。
    public static func store(
        _ data: Data, as name: String, in root: URL = FileManager.default.temporaryDirectory
    ) throws -> URL {
        let directory = root.appendingPathComponent(directoryPrefix + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(name)
        do {
            try data.write(to: destination)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
        return destination
    }

    /// remove 删掉 `adopt` 或 `store` 建出来的子目录；别的位置的文件一概不碰，免得清理时误删用户的原文件。
    public static func remove(_ url: URL, in root: URL = FileManager.default.temporaryDirectory) {
        let directory = url.deletingLastPathComponent()
        guard directory.lastPathComponent.hasPrefix(directoryPrefix),
            directory.deletingLastPathComponent().standardizedFileURL.path == root.standardizedFileURL.path
        else { return }
        try? FileManager.default.removeItem(at: directory)
    }
}
