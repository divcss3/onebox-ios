import Foundation
import Testing

@testable import ToolSystem

/// 提示怎么写、候选项菜单里有哪些项、状态行写什么：逐条对应 Web `SettingField.vue` 里的写法与测试。
struct SystemPresentationTests {
    private let shanghai = TimeZone(identifier: "Asia/Shanghai")!

    // MARK: 设置组的图标

    @Test("设置组的图标：认识的组各有各的，服务器新加的、不认识的组用齿轮，每一组都有图标")
    func groupSymbols() {
        #expect(GroupSymbol.name(for: "deepseek") == "sparkles")
        #expect(GroupSymbol.name(for: "openrouter") == "sparkles")
        #expect(GroupSymbol.name(for: "backup") == "externaldrive.badge.icloud")
        #expect(GroupSymbol.name(for: "future-group") == "gearshape")
        let known = [
            "deepseek", "openrouter", "backup", "tencent-map", "agent", "clash", "binance", "bark", "vnstat", "meter",
        ]
        #expect(known.allSatisfy { GroupSymbol.name(for: $0) != "gearshape" }, "目前已有的十组都不该落到兜底的齿轮上")
    }

    // MARK: 设置项

    @Test("提示：没有默认值就只有说明；有默认值接上「默认 X。」，清空后保存会回到它")
    func hint() {
        #expect(apiKey.hint == "在 DeepSeek 开放平台创建。")
        #expect(model.hint == "工具调用 DeepSeek 时默认使用的模型名称。默认 deepseek-chat。")
    }

    @Test("占位：密钥才有，写「粘贴 名称」；文本设置没有")
    func placeholder() {
        #expect(apiKey.placeholder == "粘贴 API Key")
        #expect(model.placeholder.isEmpty)
    }

    @Test("保存记录：保存过才有，写「谁 更新于 时间」，时间是读者所在时区的；没保存过没有这一行")
    func status() {
        #expect(modelSaved.status(timeZone: shanghai) == "alice@example.test 更新于 2026-11-21 18:00")
        #expect(model.status(timeZone: shanghai) == nil)
        #expect(apiKey.status(timeZone: shanghai) == nil)
    }

    @Test("清空后保存：有默认值回到默认值，没有默认值就是清除")
    func clearsToNothing() {
        #expect(!model.clearsToNothing)
        #expect(apiKey.clearsToNothing)
    }

    @Test("能一键恢复默认的只有保存过、又有默认值的项")
    func restoreDefault() {
        #expect(modelSaved.canRestoreDefault)
        #expect(!model.canRestoreDefault, "还在用默认值，没有可恢复的")
        #expect(!apiKeySet.canRestoreDefault, "没有默认值可回，只能清空后保存")
        #expect(!apiKey.canRestoreDefault)
    }

    @Test("是不是有候选项来源，看 options_from 是否为空")
    func listed() {
        #expect(choice.isListed)
        #expect(!model.isListed)
    }

    // MARK: 一组的密钥

    @Test("一组的凭据是所有密钥当前值拼在一起：换了 Key 它就变，别的设置项变了它不变")
    func credential() {
        let before = group("deepseek", [model, apiKeySet, choice])
        #expect(before.credential == secretValue)

        let otherSettingSaved = group("deepseek", [modelSaved, apiKeySet, choice])
        #expect(otherSettingSaved.credential == before.credential)

        let newKey = setting("deepseek.api_key", label: "API Key", kind: .secret, value: "FixtureSecret_new")
        #expect(group("deepseek", [model, newKey, choice]).credential == "FixtureSecret_new")
        #expect(group("deepseek", [model]).credential.isEmpty)
    }

    @Test("两把密钥按顺序用换行拼起来")
    func credentialJoinsEveryKey() {
        let second = setting("deepseek.other", label: "另一把", kind: .secret, value: "FixtureSecret_two")
        #expect(group("deepseek", [apiKeySet, second]).credential == "\(secretValue)\nFixtureSecret_two")
    }

    // MARK: 候选项菜单

    private let foo = OptionChoice(value: "acme/foo:free", label: "Acme: Foo (free)")
    private let bar = OptionChoice(value: "acme/bar", label: "Acme: Bar")

    @Test("菜单：第一项永远是「（未设置）」，后面是服务器给的候选项")
    func menuStartsWithUnset() {
        let list = ChoiceList.menu(choices: [foo, bar], draft: "", state: .ok)
        #expect(list.map(\.label) == ["（未设置）", "Acme: Foo (free)", "Acme: Bar"])
        #expect(list.map(\.value) == ["", "acme/foo:free", "acme/bar"])
    }

    @Test("现在的值在候选项里：不多出一项")
    func currentValueInTheListAddsNothing() {
        let list = ChoiceList.menu(choices: [foo, bar], draft: "acme/bar", state: .ok)
        #expect(list.map(\.value) == ["", "acme/foo:free", "acme/bar"])
    }

    @Test("现在的值掉出了候选项：留着，插在第二项，注明不在候选项里")
    func droppedValueStaysAndSaysSo() {
        let list = ChoiceList.menu(choices: [foo, bar], draft: "old/gone", state: .ok)
        #expect(list.map(\.label) == ["（未设置）", "old/gone（不在候选项里）", "Acme: Foo (free)", "Acme: Bar"])
        #expect(list[1].value == "old/gone")
    }

    @Test("候选项还没取到或取不到：不能说它不在候选项里，只是不知道，原样写值")
    func unknownIsNotTheSameAsMissing() {
        for state in [ChoicesState.loading, .noKey, .failed] {
            let list = ChoiceList.menu(choices: [], draft: "acme/foo:free", state: state)
            #expect(list.map(\.label) == ["（未设置）", "acme/foo:free"], "\(state)")
        }
    }

    // MARK: 候选项状态行

    @Test("状态行：取的时候说在取")
    func statusWhileLoading() {
        #expect(ChoiceList.status(state: .loading, note: "旧说明", count: 3) == "正在加载候选项…")
    }

    @Test("状态行：取到了是服务器的说明加项数；没有说明就只有项数")
    func statusWhenLoaded() {
        #expect(ChoiceList.status(state: .ok, note: "", count: 2) == "共 2 项")
        #expect(
            ChoiceList.status(
                state: .ok, note: "未纳入近 7 天调用量，已只按性能指数排序。", count: 1)
                == "未纳入近 7 天调用量，已只按性能指数排序。共 1 项")
    }

    @Test("状态行：没填 Key 与没取成都是原因本身")
    func statusWhenItFailed() {
        #expect(ChoiceList.status(state: .failed, note: "连不上 OpenRouter", count: 0) == "连不上 OpenRouter")
        #expect(ChoiceList.status(state: .noKey, note: "还没有设置 Key", count: 0) == "还没有设置 Key")
    }
}
