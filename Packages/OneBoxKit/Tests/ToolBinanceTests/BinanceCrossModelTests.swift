import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

/// 金叉死叉的订阅对齐 Web 的 `CrossAlert.vue`：全平台只有一条订阅，同一时刻只订一个周期；开关只在订阅的那个周期的图下面是开的；
/// 先按点下去的样子显示，保存失败再退回去；读与存都在路上时开关停用。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BinanceCrossModelTests {
    private struct ThrowingCrossAPI: BinanceCrossAPI {
        let error: any Error

        func cross() async throws -> BinanceCrossSubscription { throw error }
        func setCross(_ interval: String) async throws -> BinanceCrossSubscription { throw error }
    }

    /// shown 是读完之后的订阅：服务器那边订阅的是 `subscribed`（空串是没有订阅）。
    private func shown(_ subscribed: String = "") async -> (BinanceCrossModel, ScriptedCrossAPI) {
        let api = ScriptedCrossAPI()
        api.readAnswer = .success(BinanceCrossSubscription(interval: subscribed))
        let model = BinanceCrossModel(api: api)
        await model.load()
        return (model, api)
    }

    /// saved 点一下开关（改订 `target`）并等保存完成。
    private func save(_ model: BinanceCrossModel, _ target: String) async {
        await model.save(target)?.value
    }

    // MARK: 读

    @Test("一开始什么也不知道，开关停用；读到之前一直如此，读完才放开，且只读了一次")
    func readsOnceAndKnowsNothingUntilThen() async {
        let api = ScriptedCrossAPI()
        api.readAnswer = .success(BinanceCrossSubscription(interval: "3m"))
        api.readHold.isOn = true
        let model = BinanceCrossModel(api: api)
        #expect(model.isBusy)
        #expect(model.subscribed == nil)
        #expect(!model.isOn(for: .minutes3))

        let reading = Task { await model.load() }
        #expect(await eventually { api.readHold.count == 1 })
        #expect(model.isBusy)
        #expect(!model.isOn(for: .minutes3))

        api.readHold.release()
        await reading.value
        #expect(api.reads == 1)
        #expect(!model.isBusy)
        #expect(model.subscribed == "3m")
        #expect(model.isOn(for: .minutes3))
        #expect(model.failure.isEmpty)
    }

    @Test("开关只在订阅的那个周期上是开的；看着别的周期时，说明现在订阅的是哪个")
    func onlyUnderTheSubscribedInterval() async {
        let (model, _) = await shown("3m")
        #expect(model.isOn(for: .minutes3))
        #expect(model.elsewhere(for: .minutes3) == nil)
        for other in [BinanceKlineInterval.minutes15, .hours4, .day1] {
            #expect(!model.isOn(for: other), "\(other)")
            #expect(model.elsewhere(for: other) == "3分", "\(other)")
        }
    }

    @Test("没订阅时：哪个周期都是关的，也不说「现在订阅的是」")
    func notSubscribed() async {
        let (model, _) = await shown("")
        for interval in BinanceKlineInterval.allCases {
            #expect(!model.isOn(for: interval))
            #expect(model.elsewhere(for: interval) == nil)
        }
    }

    @Test("服务器认识的周期比页面能选的多：不认得的名字原样写出来，不藏起来")
    func unknownIntervalIsShownAsIs() async {
        let (model, _) = await shown("1m")
        #expect(model.elsewhere(for: .minutes3) == "1m")
        #expect(!model.isOn(for: .minutes3))
    }

    @Test("读失败：说原因，回到「不知道」，开关仍可试着用")
    func readFailureStillLetsTheSwitchBeTried() async {
        let api = ScriptedCrossAPI()
        api.readAnswer = .failure(ApiError(status: 0, message: "连不上服务器"))
        let model = BinanceCrossModel(api: api)
        await model.load()
        #expect(model.failure == "连不上服务器")
        #expect(model.subscribed == nil)
        #expect(!model.isBusy)

        await save(model, "3m")
        #expect(api.saves == ["3m"])
        #expect(model.isOn(for: .minutes3))
        #expect(model.failure.isEmpty)
    }

    @Test("读失败而不是服务器的话：用兜底文案，不把内部细节讲给用户")
    func unknownErrorsUseTheFallback() async {
        struct Boom: Error {}
        let model = BinanceCrossModel(api: ThrowingCrossAPI(error: Boom()))
        await model.load()
        #expect(model.failure == "读取订阅状态失败")
        model.save("3m")
        #expect(await eventually { model.failure == "保存订阅失败" })
    }

    @Test("再展开时再读一次：上一次的说明不带过来，读失败就回到「不知道」")
    func readingAgainStartsFresh() async {
        let api = ScriptedCrossAPI()
        api.readAnswer = .success(BinanceCrossSubscription(interval: "3m"))
        let model = BinanceCrossModel(api: api)
        await model.load()
        #expect(model.isOn(for: .minutes3))

        api.readAnswer = .failure(ApiError(status: 0, message: "连不上服务器"))
        await model.load()
        #expect(model.failure == "连不上服务器")
        #expect(model.subscribed == nil)
        #expect(!model.isOn(for: .minutes3))

        api.readAnswer = .success(BinanceCrossSubscription(interval: "15m"))
        await model.load()
        #expect(model.failure.isEmpty)
        #expect(model.isOn(for: .minutes15))
        #expect(api.reads == 3)
    }

    @Test("任务被取消（图收起了）不是失败，读到的也不采用")
    func cancellationIsNotAFailure() async {
        let api = ScriptedCrossAPI()
        api.readAnswer = .failure(ApiError(status: 0, message: "连不上服务器"))
        api.readHold.isOn = true
        let model = BinanceCrossModel(api: api)
        let reading = Task { await model.load() }
        #expect(await eventually { api.readHold.count == 1 })
        reading.cancel()
        api.readHold.release()
        await reading.value
        #expect(model.failure.isEmpty)
        #expect(model.subscribed == nil)
    }

    @Test("两次读取同时在路上：只认后发出的那次，先发的回来了也不放开开关")
    func onlyTheLatestReadCounts() async {
        let api = ScriptedCrossAPI()
        api.readAnswer = .success(BinanceCrossSubscription(interval: "3m"))
        api.readHold.isOn = true
        let model = BinanceCrossModel(api: api)
        let first = Task { await model.load() }
        #expect(await eventually { api.readHold.count == 1 })
        api.readAnswer = .success(BinanceCrossSubscription(interval: "15m"))
        let second = Task { await model.load() }
        #expect(await eventually { api.readHold.count == 2 })

        api.readHold.releaseFirst()
        await first.value
        #expect(model.subscribed == nil)
        #expect(model.isBusy)

        api.readHold.releaseFirst()
        await second.value
        #expect(model.subscribed == "15m")
        #expect(!model.isBusy)
    }

    // MARK: 存

    @Test("打开开关：订阅图此刻的这个周期")
    func subscribes() async {
        let (model, api) = await shown("")
        await save(model, "15m")
        #expect(api.saves == ["15m"])
        #expect(model.isOn(for: .minutes15))
        #expect(!model.isBusy)
        #expect(model.failure.isEmpty)
    }

    @Test("关上开关：取消订阅，保存的是空串")
    func cancels() async {
        let (model, api) = await shown("3m")
        await save(model, "")
        #expect(api.saves == [""])
        #expect(!model.isOn(for: .minutes3))
        #expect(model.subscribed == "")
        #expect(model.elsewhere(for: .minutes15) == nil)
    }

    @Test("在另一个周期上打开：订阅改到这个周期，原来那个周期的开关自然关了")
    func movesTheSubscription() async {
        let (model, api) = await shown("3m")
        await save(model, "15m")
        #expect(api.saves == ["15m"])
        #expect(model.isOn(for: .minutes15))
        #expect(model.elsewhere(for: .minutes15) == nil)
        #expect(!model.isOn(for: .minutes3))
        #expect(model.elsewhere(for: .minutes3) == "15分")
    }

    @Test("服务器回什么就是订阅成了什么，以它为准")
    func serverValueWins() async {
        let (model, api) = await shown("")
        api.saveAnswer = .success(BinanceCrossSubscription(interval: "4h"))
        await save(model, "3m")
        #expect(!model.isOn(for: .minutes3))
        #expect(model.subscribed == "4h")
        #expect(model.elsewhere(for: .minutes3) == "4小时")
    }

    @Test("点下去的同一刻开关就变了，不等一次网络往返；保存在路上时再点没有用")
    func optimisticAndNotFlippedWhileBusy() async {
        let (model, api) = await shown("")
        api.saveHold.isOn = true
        let task = model.save("3m")
        // 同步生效：开关的绑定在点下去的这一刻就要读到新值，否则它会先弹回去再动。
        #expect(model.isOn(for: .minutes3))
        #expect(model.isBusy)
        #expect(model.save("15m") == nil)
        #expect(model.save("") == nil)
        #expect(model.isOn(for: .minutes3))
        #expect(await eventually { api.saveHold.count == 1 })

        api.saveHold.release()
        await task?.value
        #expect(!model.isBusy)
        #expect(api.saves == ["3m"])
    }

    @Test("读还没回来时点开关没有用，也不发请求")
    func ignoredWhileReading() {
        let api = ScriptedCrossAPI()
        let model = BinanceCrossModel(api: api)
        #expect(model.save("3m") == nil)
        #expect(model.save("") == nil)
        #expect(model.subscribed == nil)
        #expect(api.saves.isEmpty)
    }

    @Test("再展开时读的过程中开关停用，读完才放开")
    func busyWhileReadingAgain() async {
        let (model, api) = await shown("3m")
        #expect(!model.isBusy)
        api.readHold.isOn = true
        let reading = Task { await model.load() }
        #expect(await eventually { api.readHold.count == 1 })
        #expect(model.isBusy)
        #expect(model.save("") == nil)
        api.readHold.release()
        await reading.value
        #expect(!model.isBusy)
    }

    @Test("保存在路上时又读了一次：读的是更新的，晚到的保存结果不盖掉它")
    func staleSaveResultIsIgnored() async {
        let (model, api) = await shown("")
        api.saveHold.isOn = true
        let saving = model.save("3m")
        #expect(await eventually { api.saveHold.count == 1 })
        api.readAnswer = .success(BinanceCrossSubscription(interval: "15m"))
        await model.load()
        #expect(model.subscribed == "15m")
        api.saveHold.release()
        await saving?.value
        #expect(model.subscribed == "15m")
        #expect(!model.isBusy)
    }

    @Test("保存失败：开关退回原来的样子，并说原因")
    func saveFailurePutsTheSwitchBack() async {
        let (model, api) = await shown("15m")
        api.saveAnswer = .failure(ApiError(status: 500, message: "服务器出错了"))
        await save(model, "3m")
        #expect(!model.isOn(for: .minutes3))
        #expect(model.subscribed == "15m")
        #expect(model.elsewhere(for: .minutes3) == "15分")
        #expect(model.failure == "服务器出错了")
        #expect(!model.isBusy)
    }

    @Test("保存失败时原来不知道订阅了什么：退回「不知道」")
    func saveFailureWhenNothingWasKnown() async {
        let api = ScriptedCrossAPI()
        api.readAnswer = .failure(ApiError(status: 0, message: "连不上服务器"))
        let model = BinanceCrossModel(api: api)
        await model.load()
        api.saveAnswer = .failure(ApiError(status: 500, message: "服务器出错了"))
        await save(model, "3m")
        #expect(model.subscribed == nil)
        #expect(model.failure == "服务器出错了")
    }

    @Test("一次改动成功了，上一次的失败说明立刻消失")
    func failureGoesAwayOnceAChangeGoesThrough() async {
        let (model, api) = await shown("")
        api.saveAnswer = .failure(ApiError(status: 0, message: "连不上服务器"))
        await save(model, "3m")
        #expect(!model.failure.isEmpty)

        api.saveAnswer = nil
        await save(model, "3m")
        #expect(model.failure.isEmpty)
        #expect(model.isOn(for: .minutes3))
    }

    @Test("改动在路上的时候，说明已经先清了：看不到上一次的失败")
    func failureIsClearedWhenAChangeStarts() async {
        let (model, api) = await shown("")
        api.saveAnswer = .failure(ApiError(status: 0, message: "连不上服务器"))
        await save(model, "3m")
        #expect(!model.failure.isEmpty)

        api.saveAnswer = nil
        api.saveHold.isOn = true
        let task = model.save("3m")
        #expect(model.failure.isEmpty)
        #expect(await eventually { api.saveHold.count == 1 })
        api.saveHold.release()
        await task?.value
        #expect(model.failure.isEmpty)
    }
}
