import Foundation

/// Empty 是「不关心 data」的响应类型：接口成功只表示做成了，data 是 null 或任何东西都行。
public struct Empty: Decodable, Sendable, Equatable {
    public init() {}

    public init(from decoder: any Decoder) throws {}
}

// 服务器的所有 JSON 接口都包在信封里：`{"code":0,"message":"ok","data":…}`；code 为 0 才是成功。
// 解析分三步而不是一次解到 `Envelope<T>`：先只看有没有 code 与 message，才能分清「不是信封」
// 与「是信封但 data 的形状不对」，这两种失败对用户说的话不同。

/// EnvelopeHead 是信封的固定部分；只要这两项在，就认它是信封（与 Web 的 `isEnvelope` 同口径）。
struct EnvelopeHead: Decodable {
    let code: Int
    let message: String
}

/// EnvelopeData 取信封里的 data。data 缺失或是 null 时，按「null」去解 `Value`：
/// `Empty` 与可选类型接得住，其余类型解不了，算形状不对。
struct EnvelopeData<Value: Decodable>: Decodable {
    let data: Value

    private enum CodingKeys: String, CodingKey { case data }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try container.decodeIfPresent(Value.self, forKey: .data) {
            data = value
        } else {
            data = try JSONDecoder().decode(Value.self, from: Data("null".utf8))
        }
    }
}

/// EnvelopeFailureData 取失败信封里随之而来的 data（比如指明哪个字段有问题）。
struct EnvelopeFailureData: Decodable {
    let data: JSONValue?
}
