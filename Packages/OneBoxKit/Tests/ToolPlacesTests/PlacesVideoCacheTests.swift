import Foundation
import Testing

@testable import ToolPlaces

struct PlacesVideoCacheTests {
    private let cache = PlacesVideoCache(
        directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("places-cache-test-\(UUID().uuidString)", isDirectory: true))

    private func video(_ id: String, revision: Int = 1) -> MediaItem {
        MediaItem(
            id: id, placeID: "p", kind: .video(duration: 12), takenAt: Fixed.now, year: 2026, month: 12,
            aspect: 16.0 / 9.0, revision: revision)
    }

    /// age 把一个文件的修改时间拨到 `seconds` 秒之前：同一秒里连写几个文件，谁新谁旧要由测试说了算。
    private func age(_ url: URL, seconds: TimeInterval) throws {
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(-seconds)], ofItemAtPath: url.path)
    }

    private func names() -> Set<String> {
        Set(((try? FileManager.default.contentsOfDirectory(atPath: cache.directory.path)) ?? []))
    }

    @Test("文件名带着编号与修订号：库里换了文件（修订号变了）就是另一个文件，读不到旧的")
    func fileNameCarriesTheRevision() {
        #expect(cache.url(for: video("103")).lastPathComponent == "103-1.mp4")
        #expect(cache.url(for: video("103", revision: 2)).lastPathComponent == "103-2.mp4")
    }

    @Test("没下载过的是 nil；落盘之后能取到，字节原样")
    func storeThenRead() throws {
        let item = video("103")
        #expect(cache.existing(for: item) == nil)
        let stored = try cache.store(Data([1, 2, 3]), for: item)
        #expect(cache.existing(for: item) == stored)
        #expect(try Data(contentsOf: stored) == Data([1, 2, 3]))
        #expect(cache.existing(for: video("103", revision: 2)) == nil)
    }

    @Test("空文件不算下载好了：播放器打不开它")
    func emptyFileIsNotCached() throws {
        let item = video("103")
        _ = try cache.store(Data(), for: item)
        #expect(cache.existing(for: item) == nil)
    }

    @Test("最多留 3 段：超出的删掉最久没看的，刚落盘的那段一定在")
    func keepsTheNewestThree() throws {
        let oldest = try cache.store(Data([1]), for: video("1"))
        try age(oldest, seconds: 400)
        let second = try cache.store(Data([2]), for: video("2"))
        try age(second, seconds: 300)
        let third = try cache.store(Data([3]), for: video("3"))
        try age(third, seconds: 200)
        _ = try cache.store(Data([4]), for: video("4"))
        #expect(names() == ["2-1.mp4", "3-1.mp4", "4-1.mp4"])
    }

    @Test("再看一遍的那段排到最近：它不会因为落盘得早就被先删")
    func watchingAgainRefreshesTheOrder() throws {
        let first = try cache.store(Data([1]), for: video("1"))
        try age(first, seconds: 400)
        let second = try cache.store(Data([2]), for: video("2"))
        try age(second, seconds: 300)
        let third = try cache.store(Data([3]), for: video("3"))
        try age(third, seconds: 200)
        #expect(cache.existing(for: video("1")) != nil)
        _ = try cache.store(Data([4]), for: video("4"))
        #expect(names() == ["1-1.mp4", "3-1.mp4", "4-1.mp4"])
    }

    @Test("同一段视频重复落盘不会占两个位置")
    func storingTwiceKeepsOneFile() throws {
        let item = video("103")
        _ = try cache.store(Data([1]), for: item)
        _ = try cache.store(Data([1, 2]), for: item)
        #expect(names() == ["103-1.mp4"])
        let url = try #require(cache.existing(for: item))
        #expect(try Data(contentsOf: url) == Data([1, 2]))
    }
}
