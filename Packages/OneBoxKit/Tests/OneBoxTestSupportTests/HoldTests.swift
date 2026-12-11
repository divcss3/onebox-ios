import Testing

@testable import OneBoxTestSupport

@MainActor
@Suite("Hold")
struct HoldTests {
    @Test("闸没打开时请求直接放行")
    func letsRequestsThroughWhileOff() async {
        let hold = Hold()

        await hold.wait()

        #expect(hold.count == 0)
    }

    @Test("闸打开后请求停在半路，release 一次放走全部")
    func releaseLetsEveryWaitingRequestGo() async {
        let hold = Hold()
        hold.isOn = true
        var finished = 0
        let first = Task {
            await hold.wait()
            finished += 1
        }
        let second = Task {
            await hold.wait()
            finished += 1
        }
        #expect(await eventually { hold.count == 2 })
        #expect(finished == 0)

        hold.release()

        #expect(await eventually { finished == 2 })
        await first.value
        await second.value
        #expect(hold.count == 0)
    }

    @Test("releaseFirst 只放最早挂起的那一个")
    func releaseFirstFreesTheOldestOnly() async {
        let hold = Hold()
        hold.isOn = true
        var order: [Int] = []
        let first = Task {
            await hold.wait()
            order.append(1)
        }
        #expect(await eventually { hold.count == 1 })
        let second = Task {
            await hold.wait()
            order.append(2)
        }
        #expect(await eventually { hold.count == 2 })

        hold.releaseFirst()

        #expect(await eventually { order == [1] })
        #expect(hold.count == 1)

        hold.release()
        #expect(await eventually { order == [1, 2] })
        await first.value
        await second.value
    }

    @Test("没有人在等时 releaseFirst 什么也不做")
    func releaseFirstWithNobodyWaitingIsHarmless() {
        let hold = Hold()

        hold.releaseFirst()

        #expect(hold.count == 0)
    }
}
