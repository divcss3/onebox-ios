import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 逐条对应 Web 的 `Composer.test.ts`：什么时候发得了、发的是什么、什么时候清空、停止只发一次。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AgentComposerModelTests {
    /// Submissions 记下 `submit` 被交来的每条消息，并按 `answer` 回答。
    @MainActor
    private final class Submissions {
        var received: [String] = []
        var answer = true
        let hold = Hold()

        func submit(_ text: String) async -> Bool {
            received.append(text)
            await hold.wait()
            return answer
        }
    }

    // MARK: 发得了发不了

    @Test("什么都没写，或只写了空白：发不了，也不会交出去")
    func cannotSendNothing() async {
        let composer = AgentComposerModel()
        let submissions = Submissions()
        #expect(!composer.canSend(running: false, blocked: ""))

        composer.text = "  \n  "
        #expect(composer.message == nil)
        #expect(!composer.canSend(running: false, blocked: ""))
        #expect(await composer.send(running: false, blocked: "", submit: submissions.submit) == false)
        #expect(submissions.received.isEmpty)
    }

    @Test("发出去的是去掉两端空白之后的文字，服务器收下后输入框清空")
    func sendsTheTrimmedTextAndClears() async {
        let composer = AgentComposerModel()
        let submissions = Submissions()
        composer.text = "  看看磁盘\n再看内存  "

        #expect(await composer.send(running: false, blocked: "", submit: submissions.submit))

        #expect(submissions.received == ["看看磁盘\n再看内存"])
        #expect(composer.text.isEmpty)
        #expect(!composer.sending)
    }

    @Test("服务器没收下：写好的字留着，可以再发")
    func keepsTheDraftWhenRefused() async {
        let composer = AgentComposerModel()
        let submissions = Submissions()
        submissions.answer = false
        composer.text = "重要的一长段话"

        #expect(await composer.send(running: false, blocked: "", submit: submissions.submit) == false)

        #expect(composer.text == "重要的一长段话")
        #expect(composer.canSend(running: false, blocked: ""))
    }

    @Test("等服务器回答的时候又写了新的：那是下一条，不清掉")
    func doesNotWipeWhatWasTypedMeanwhile() async {
        let composer = AgentComposerModel()
        let submissions = Submissions()
        submissions.hold.isOn = true
        composer.text = "第一条"

        let sending = Task { await composer.send(running: false, blocked: "", submit: submissions.submit) }
        #expect(await eventually { submissions.hold.count == 1 })
        composer.text = "第二条写到一半"
        submissions.hold.release()

        #expect(await sending.value)
        #expect(composer.text == "第二条写到一半")
    }

    @Test("服务器回答之前再触发一次：只发一次")
    func sendsOnlyOnce() async {
        let composer = AgentComposerModel()
        let submissions = Submissions()
        submissions.hold.isOn = true
        composer.text = "你好"

        let first = Task { await composer.send(running: false, blocked: "", submit: submissions.submit) }
        #expect(await eventually { composer.sending })
        #expect(await composer.send(running: false, blocked: "", submit: submissions.submit) == false)
        submissions.hold.release()
        #expect(await first.value)

        #expect(submissions.received == ["你好"])
    }

    // MARK: 暂时不能发

    @Test("有原因时发不了、不交出去，但草稿照常能写；原因没了就恢复")
    func blocked() async {
        let composer = AgentComposerModel()
        let submissions = Submissions()
        composer.text = "先写着"

        #expect(!composer.canSend(running: false, blocked: "没连上 Codex 服务，暂时不能发消息"))
        #expect(
            await composer.send(running: false, blocked: "没连上 Codex 服务，暂时不能发消息", submit: submissions.submit)
                == false)
        #expect(submissions.received.isEmpty)
        #expect(composer.text == "先写着")

        #expect(composer.canSend(running: false, blocked: ""))
    }

    @Test("有回合在跑：不能发，草稿留着")
    func running() async {
        let composer = AgentComposerModel()
        let submissions = Submissions()
        composer.text = "下一条"

        #expect(!composer.canSend(running: true, blocked: ""))
        #expect(await composer.send(running: true, blocked: "", submit: submissions.submit) == false)
        #expect(submissions.received.isEmpty)
        #expect(composer.text == "下一条")
        #expect(composer.canSend(running: false, blocked: ""))
    }

    // MARK: 停止

    @Test("同一刻点两次停止：只发一次；上一次回来之后可以再停")
    func stopsOnce() async {
        let composer = AgentComposerModel()
        let hold = Hold()
        hold.isOn = true
        var stops = 0
        let stop: @MainActor () async -> Void = {
            stops += 1
            await hold.wait()
        }

        let first = Task { await composer.halt(stop: stop) }
        #expect(await eventually { composer.stopping })
        await composer.halt(stop: stop)
        #expect(stops == 1)

        hold.release()
        await first.value
        #expect(!composer.stopping)

        hold.isOn = false
        await composer.halt(stop: stop)
        #expect(stops == 2)
    }

    // MARK: 长度

    @Test("超过服务器的上限（按 Unicode 字符数）就截掉多出来的；没超过的不动")
    func clamp() {
        let composer = AgentComposerModel()
        composer.text = String(repeating: "字", count: AgentComposerModel.maxScalars)
        composer.clamp()
        #expect(composer.text.unicodeScalars.count == 20_000)

        composer.text = String(repeating: "字", count: AgentComposerModel.maxScalars + 500)
        composer.clamp()
        #expect(composer.text.unicodeScalars.count == 20_000)

        composer.text = "短"
        composer.clamp()
        #expect(composer.text == "短")
    }

    @Test("一个表情在服务器眼里可能是好几个字符：按字符数截，不按显示出来的个数")
    func clampCountsScalars() {
        let composer = AgentComposerModel()
        composer.text = String(repeating: "👨‍👩‍👧", count: 6_000)
        composer.clamp()
        #expect(composer.text.unicodeScalars.count <= 20_000)
        #expect(composer.text.unicodeScalars.count > 19_990)
    }
}
