import Foundation
import Testing

@testable import ToolWeizhang

/// 临时目录里的视频文件：怎么落脚、怎么读一片、清理时只动自己建的目录。
struct VideoFileTests {
    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("video-file-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func write(_ bytes: [UInt8], named name: String, in directory: URL) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try Data(bytes).write(to: url)
        return url
    }

    @Test("拷进来：原文件还在，副本在自己的子目录里，内容一样")
    func adoptCopies() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try write([1, 2, 3], named: "a.mp4", in: root)

        let copy = try TempVideoStore.adopt(source, as: "a.mp4", move: false, in: root)

        #expect(FileManager.default.fileExists(atPath: source.path))
        #expect(try Data(contentsOf: copy) == Data([1, 2, 3]))
        #expect(copy.deletingLastPathComponent().lastPathComponent.hasPrefix("weizhang-video-"))
        #expect(copy.lastPathComponent == "a.mp4")
    }

    @Test("搬进来：相册导出的临时文件不必再拷一份")
    func adoptMoves() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try write([1, 2, 3], named: "a.mp4", in: root)

        let moved = try TempVideoStore.adopt(source, as: "a.mp4", move: true, in: root)

        #expect(!FileManager.default.fileExists(atPath: source.path))
        #expect(try Data(contentsOf: moved) == Data([1, 2, 3]))
    }

    @Test("同名的两个视频各占一个目录，不互相覆盖")
    func sameNamesDoNotCollide() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try write([1], named: "a.mp4", in: root)
        let second = try write([2], named: "b.mp4", in: root)

        let one = try TempVideoStore.adopt(first, as: "DRIVE.MP4", move: false, in: root)
        let two = try TempVideoStore.adopt(second, as: "DRIVE.MP4", move: false, in: root)

        #expect(one != two)
        #expect(try Data(contentsOf: one) == Data([1]))
        #expect(try Data(contentsOf: two) == Data([2]))
    }

    @Test("存下来：内存里的字节写进自己的子目录，和拷进来的一样用同一套清理")
    func storeWritesIntoItsOwnDirectory() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let stored = try TempVideoStore.store(Data([7, 8, 9]), as: "report-3.mp4", in: root)

        #expect(try Data(contentsOf: stored) == Data([7, 8, 9]))
        #expect(stored.lastPathComponent == "report-3.mp4")
        #expect(stored.deletingLastPathComponent().lastPathComponent.hasPrefix("weizhang-video-"))
        TempVideoStore.remove(stored, in: root)
        #expect(!FileManager.default.fileExists(atPath: stored.deletingLastPathComponent().path))
    }

    @Test("存不下时不留下空目录")
    func storeLeavesNoEmptyDirectoryBehind() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        // 名字里带路径分隔符，目标文件所在的目录并不存在，写入必然失败。
        #expect(throws: (any Error).self) {
            _ = try TempVideoStore.store(Data([1]), as: "missing/report.mp4", in: root)
        }
        #expect((try FileManager.default.contentsOfDirectory(atPath: root.path)).isEmpty)
    }

    @Test("清理删掉自己建的子目录，别的文件一概不碰")
    func removeOnlyDeletesItsOwnDirectory() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try write([1], named: "a.mp4", in: root)
        let adopted = try TempVideoStore.adopt(source, as: "a.mp4", move: false, in: root)

        // 不是 adopt 建的目录里的文件（比如用户「文件」里的原文件）：不能因为清理被删。
        TempVideoStore.remove(source, in: root)
        #expect(FileManager.default.fileExists(atPath: source.path))

        // 目录名对、但不在这个根目录下：同样不碰。
        let otherRoot = try makeRoot()
        defer { try? FileManager.default.removeItem(at: otherRoot) }
        TempVideoStore.remove(adopted, in: otherRoot)
        #expect(FileManager.default.fileExists(atPath: adopted.path))

        TempVideoStore.remove(adopted, in: root)
        #expect(!FileManager.default.fileExists(atPath: adopted.deletingLastPathComponent().path))
    }

    @Test("选好的视频：大小读文件的，修改时间用原文件的")
    func pickedVideoKeepsTheOriginalModifiedTime() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try write([1, 2, 3, 4], named: "a.mp4", in: root)

        let picked = try PickedVideo(
            copy: url, name: "DRIVE0001.MP4", modified: Date(timeIntervalSince1970: 1_700_000_000.5))

        #expect(picked.size == 4)
        #expect(picked.name == "DRIVE0001.MP4")
        #expect(picked.lastModified == 1_700_000_000_500)
    }

    @Test("拿不到修改时间时用现在")
    func pickedVideoFallsBackToNow() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try write([1], named: "a.mp4", in: root)
        let before = Int64(Date().timeIntervalSince1970 * 1000)

        let picked = try PickedVideo(copy: url, name: "a.mp4", modified: nil)

        #expect(picked.lastModified >= before)
    }

    @Test("按字节范围读一片：最后一片短，越过末尾读到空")
    func readsSlices() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try write(Array(0..<25), named: "a.mp4", in: root)
        let file = LocalVideoFile(try PickedVideo(copy: url, name: "a.mp4", modified: nil))

        #expect(try await file.read(offset: 0, length: 10) == Data(0..<10))
        #expect(try await file.read(offset: 10, length: 10) == Data(10..<20))
        #expect(try await file.read(offset: 20, length: 10) == Data(20..<25))
        #expect(try await file.read(offset: 30, length: 10).isEmpty)
        #expect(file.size == 25)
    }
}
