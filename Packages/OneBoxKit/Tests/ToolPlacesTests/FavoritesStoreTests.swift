import Foundation
import Testing

@testable import ToolPlaces

struct FavoritesStoreTests {
    @Test("内存收藏：没存过是空的，存了读得出来，换一个人看不到")
    func memoryStore() {
        let store = MemoryFavoritesStore()
        #expect(store.read(owner: "a@example.test").isEmpty)
        store.write(["101", "104"], owner: "a@example.test")
        #expect(store.read(owner: "a@example.test") == ["101", "104"])
        #expect(store.read(owner: "b@example.test").isEmpty)
    }

    @Test("邮箱大小写不同的是同一个人")
    func ownerIsCaseInsensitive() {
        let store = MemoryFavoritesStore()
        store.write(["101"], owner: "Boss@Example.Test")
        #expect(store.read(owner: "boss@example.test") == ["101"])
    }

    @Test("UserDefaults 收藏：按邮箱分开存，键里的邮箱是小写；清空后读出来是空集")
    func userDefaultsStore() {
        let suite = "places-favorites-test-\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let store = UserDefaultsFavoritesStore(suiteName: suite)
        #expect(store.read(owner: "a@example.test").isEmpty)
        store.write(["105", "101"], owner: "A@Example.test")
        #expect(store.read(owner: "a@example.test") == ["101", "105"])
        #expect(store.read(owner: "b@example.test").isEmpty)
        let stored = UserDefaults(suiteName: suite)?.stringArray(forKey: "places.favorites.a@example.test")
        #expect(stored == ["101", "105"])
        store.write([], owner: "a@example.test")
        #expect(store.read(owner: "a@example.test").isEmpty)
    }
}
