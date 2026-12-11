import Foundation
import Testing

@testable import OneBoxCore

@Suite("JSONValue")
struct JSONValueTests {
    @Test("六种 JSON 值都能解码，并且保持类型")
    func decodesEveryKind() throws {
        let text = #"{"n":null,"b":true,"i":3,"d":1.5,"s":"你好","a":[1,"x"],"o":{"k":false}}"#
        let value = try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))

        let expected: JSONValue = [
            "n": .null, "b": true, "i": 3, "d": 1.5, "s": "你好",
            "a": [1, "x"], "o": ["k": false],
        ]
        #expect(value == expected)
    }

    @Test("编码后再解码得到同一个值")
    func roundTrips() throws {
        let value: JSONValue = ["field": "code", "items": [1, 2, .null], "ok": true]
        let data = try JSONEncoder().encode(value)

        #expect(try JSONDecoder().decode(JSONValue.self, from: data) == value)
    }

    @Test("按键取值与取字符串，类型不对或键不存在时是 nil")
    func accessors() {
        let value: JSONValue = ["field": "code", "count": 2]

        #expect(value["field"]?.stringValue == "code")
        #expect(value["count"]?.stringValue == nil)
        #expect(value["missing"] == nil)
        #expect(JSONValue.string("x")["field"] == nil)
    }

    @Test("布尔、数字、数组、对象与空值各有取值助手，类型不对一律是 nil")
    func typedAccessors() {
        #expect(JSONValue.bool(true).boolValue == true)
        #expect(JSONValue.number(1).boolValue == nil)
        #expect(JSONValue.string("true").boolValue == nil)

        #expect(JSONValue.number(2.5).numberValue == 2.5)
        #expect(JSONValue.string("2.5").numberValue == nil)

        #expect(JSONValue.array([1, "x"]).arrayValue == [1, "x"])
        #expect(JSONValue.object(["k": 1]).arrayValue == nil)

        #expect(JSONValue.object(["k": 1]).objectValue == ["k": 1])
        #expect(JSONValue.array([]).objectValue == nil)

        #expect(JSONValue.null.isNull)
        #expect(!JSONValue.string("").isNull)
        #expect(!JSONValue.number(0).isNull)
    }

    @Test("整数值只认没有小数部分、又在能精确表示的范围内的数")
    func integerValueIsExactOrNothing() {
        #expect(JSONValue.number(42).intValue == 42)
        #expect(JSONValue.number(-7).intValue == -7)
        #expect(JSONValue.number(0).intValue == 0)
        #expect(JSONValue.number(9_007_199_254_740_992).intValue == 9_007_199_254_740_992)

        #expect(JSONValue.number(1.5).intValue == nil)
        #expect(JSONValue.number(9_007_199_254_740_994).intValue == nil)
        #expect(JSONValue.number(-9_007_199_254_740_994).intValue == nil)
        #expect(JSONValue.number(1e300).intValue == nil)
        #expect(JSONValue.string("42").intValue == nil)
    }
}
