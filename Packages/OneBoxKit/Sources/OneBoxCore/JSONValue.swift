import Foundation

/// JSONValue 是任意一段 JSON，用来装信封里没有固定形状的 `data`（比如失败时随信封一起来的字段）。
/// 它是值类型且 `Sendable`，所以能放进 `ApiError` 跨并发域传递；`Any` 做不到这一点。
public enum JSONValue: Sendable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    /// subscript 取对象里某个键的值；自己不是对象或键不存在时是 nil。
    public subscript(key: String) -> JSONValue? {
        guard case .object(let fields) = self else { return nil }
        return fields[key]
    }

    /// stringValue 是字符串值的内容；别的类型是 nil。
    public var stringValue: String? {
        guard case .string(let text) = self else { return nil }
        return text
    }

    /// boolValue 是布尔值；别的类型是 nil（`1`、`"true"` 都不算）。
    public var boolValue: Bool? {
        guard case .bool(let flag) = self else { return nil }
        return flag
    }

    /// numberValue 是数字值；别的类型是 nil。
    public var numberValue: Double? {
        guard case .number(let number) = self else { return nil }
        return number
    }

    /// intValue 是整数值：数字、没有小数部分、在能精确表示的范围内（±2^53）才有，否则是 nil。
    /// 超出范围的数在转成 `Int` 时会悄悄失真，宁可当作没有。
    public var intValue: Int? {
        guard case .number(let number) = self, number == number.rounded(), abs(number) <= 9_007_199_254_740_992 else {
            return nil
        }
        return Int(number)
    }

    /// arrayValue 是数组的元素；别的类型是 nil。
    public var arrayValue: [JSONValue]? {
        guard case .array(let items) = self else { return nil }
        return items
    }

    /// objectValue 是对象的键值；别的类型是 nil。
    public var objectValue: [String: JSONValue]? {
        guard case .object(let fields) = self else { return nil }
        return fields
    }

    /// isNull 说明它是不是 JSON 的 `null`。
    public var isNull: Bool {
        guard case .null = self else { return false }
        return true
    }
}

extension JSONValue: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let flag = try? container.decode(Bool.self) {
            self = .bool(flag)
        } else if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else if let text = try? container.decode(String.self) {
            self = .string(text)
        } else if let items = try? container.decode([JSONValue].self) {
            self = .array(items)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let flag): try container.encode(flag)
        case .number(let number): try container.encode(number)
        case .string(let text): try container.encode(text)
        case .array(let items): try container.encode(items)
        case .object(let fields): try container.encode(fields)
        }
    }
}

extension JSONValue: ExpressibleByNilLiteral, ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral,
    ExpressibleByFloatLiteral, ExpressibleByStringLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral
{
    public init(nilLiteral: ()) { self = .null }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(floatLiteral value: Double) { self = .number(value) }
    public init(stringLiteral value: String) { self = .string(value) }
    public init(arrayLiteral elements: JSONValue...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(elements, uniquingKeysWith: { _, last in last }))
    }
}
