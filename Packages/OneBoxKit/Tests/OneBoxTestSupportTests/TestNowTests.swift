import Foundation
import OneBoxCore
import Testing

@testable import OneBoxTestSupport

@Suite("TestNow 与 RecordingAuthLog")
struct TestNowTests {
    @Test("墙上时间只由测试推进，往后推与往回拨都行")
    func advances() {
        let now = TestNow(Date(timeIntervalSince1970: 1_000))
        #expect(now.date == Date(timeIntervalSince1970: 1_000))
        now.advance(by: 30)
        #expect(now.date == Date(timeIntervalSince1970: 1_030))
        now.advance(by: -100)
        #expect(now.date == Date(timeIntervalSince1970: 930))
    }

    @Test("认证日志收集器按先后收事件，text 是它们写成的文字")
    func recordsEvents() {
        let log = RecordingAuthLog()
        log.record(.knockStarted(silent: true))
        log.record(.phaseChanged(.ready))
        #expect(log.events == [.knockStarted(silent: true), .phaseChanged(.ready)])
        #expect(log.text == "开始静默敲门\n状态变为：已登录")
    }
}
