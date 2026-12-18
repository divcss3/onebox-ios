import Testing

@testable import ToolPlaces

struct KeyedSlotTests {
    @Test("键对得上才交出值；换了一个键（视图被复用去画别的条目），旧值不能拿来用")
    func valueOnlyForItsOwnKey() {
        let slot = KeyedSlot(key: "101@1", value: "封面 A")
        #expect(slot.value(for: "101@1") == "封面 A")
        #expect(slot.value(for: "102@1") == nil)
    }

    @Test("同一张换了修订号（库里换了文件）也算另一张，不会拿旧图顶替")
    func newRevisionIsAnotherKey() {
        let item = MediaItem(
            id: "101", placeID: "p", kind: .photo, takenAt: Fixed.now, year: 2026, month: 12, aspect: 1, revision: 1)
        let replaced = MediaItem(
            id: "101", placeID: "p", kind: .photo, takenAt: Fixed.now, year: 2026, month: 12, aspect: 1, revision: 2)
        #expect(item.thumbKey != replaced.thumbKey)

        let slot = KeyedSlot(key: item.thumbKey, value: 1)
        #expect(slot.value(for: item.thumbKey) == 1)
        #expect(slot.value(for: replaced.thumbKey) == nil)
    }

    @Test("缩略图的键随编号变，同一条目前后一致")
    func thumbKeyIsStablePerItem() throws {
        let library = Fixed.library()
        let first = try #require(library.item(id: "101"))
        let second = try #require(library.item(id: "102"))
        #expect(first.thumbKey == library.item(id: "101")?.thumbKey)
        #expect(first.thumbKey != second.thumbKey)
    }
}
