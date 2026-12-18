/// KeyedSlot 记着一个值是为哪个键取来的，只在键对得上时才把它交出去。
///
/// 异步取来的图放在视图的 `@State` 里时要认条目：地图上的标注视图会被 MapKit 回收复用，视图里的状态跟着留下来，
/// 同一个视图先后画不同的条目，不认键的话，新条目就会画上旧条目的图（气泡的照片与点开后的列表对不上）。
struct KeyedSlot<Value> {
    private let key: String
    private let stored: Value

    init(key: String, value: Value) {
        self.key = key
        stored = value
    }

    /// value 是 `key` 对应的值；这个槽里装的是别的键取来的，就是 nil。
    func value(for key: String) -> Value? {
        self.key == key ? stored : nil
    }
}
