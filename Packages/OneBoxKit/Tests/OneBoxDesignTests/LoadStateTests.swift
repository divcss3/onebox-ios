import OneBoxCore
import Testing

@testable import OneBoxDesign

/// LoadState 的转换对应 Web 各页「正在加载 → 失败带重试 → 有数据」的写法，
/// 另有一条：已经有数据时刷新失败，旧数据留着（Web 的「暂时刷新不了，下面显示的是上一次取到的内容」）。
struct LoadStateTests {
    @Test("新的状态是加载中，没有数据也没有失败")
    func startsLoading() {
        let state = LoadState<Int>.loading
        #expect(state.isLoading)
        #expect(state.value == nil)
        #expect(state.failureMessage == nil)
    }

    @Test("成功：不论从哪个状态来，都变成有数据")
    func finishSuccess() {
        for var state in [LoadState<Int>.loading, .failed("坏了"), .loaded(1)] {
            let stale = state.finish(.success(2))
            #expect(state == .loaded(2))
            #expect(stale == false)
        }
    }

    @Test("第一次加载失败：用服务器的原话，没有数据可留，所以是失败态")
    func firstLoadFails() {
        var state = LoadState<Int>.loading
        let stale = state.finish(.failure(ApiError(status: 503, message: "服务暂时不可用（HTTP 503）")))
        #expect(state == .failed("服务暂时不可用（HTTP 503）"))
        #expect(state.failureMessage == "服务暂时不可用（HTTP 503）")
        #expect(stale == false)
    }

    @Test("不是 ApiError 的失败用兜底文案，不把内部的错误说给用户")
    func unknownErrorUsesFallback() {
        struct Internal: Error, CustomStringConvertible { var description: String { "kaboom at line 42" } }
        var state = LoadState<Int>.loading
        _ = state.finish(.failure(Internal()))
        #expect(state == .failed(Messages.fallbackFailure))
    }

    @Test("已有数据时刷新失败：旧数据留着，并告知「过期」")
    func refreshFailureKeepsData() {
        var state = LoadState<Int>.loaded(7)
        let stale = state.finish(.failure(ApiError(status: 0, message: Messages.networkFailure)))
        #expect(state == .loaded(7))
        #expect(stale == true)
    }

    @Test("重试：失败态回到加载中")
    func restartFromFailure() {
        var state = LoadState<Int>.failed("坏了")
        state.restart()
        #expect(state.isLoading)
    }

    @Test("重新加载：已有数据的保持原样，不让内容闪成「正在加载…」")
    func restartKeepsData() {
        var state = LoadState<Int>.loaded(7)
        state.restart()
        #expect(state == .loaded(7))
    }

    @Test("加载中再重新加载还是加载中")
    func restartWhileLoading() {
        var state = LoadState<Int>.loading
        state.restart()
        #expect(state.isLoading)
    }

    @Test("value 与 failureMessage 只在对应的状态里有")
    func accessors() {
        #expect(LoadState<Int>.loaded(3).value == 3)
        #expect(LoadState<Int>.loaded(3).failureMessage == nil)
        #expect(LoadState<Int>.failed("坏了").value == nil)
        #expect(LoadState<Int>.failed("坏了").failureMessage == "坏了")
        #expect(!LoadState<Int>.loaded(3).isLoading)
    }
}
