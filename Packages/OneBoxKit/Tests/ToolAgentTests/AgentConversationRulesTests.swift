import CoreGraphics
import Testing

@testable import ToolAgent

/// 对话页的跟随规则对应 Web 的 `ChatLog.test.ts`；差异分行是 iOS 自己加的。
struct AgentConversationRulesTests {
    private func turns(_ ids: String...) -> [AgentTurn] {
        ids.map { AgentTurn(id: $0, status: .completed) }
    }

    // MARK: 贴着底部

    @Test("离底部不到 120 点算贴着底部：新内容来时跟着走；再往上就是用户在翻，不打扰")
    func stickDistance() {
        #expect(AgentScrollRules.isStuck(distanceToBottom: 0))
        #expect(AgentScrollRules.isStuck(distanceToBottom: 120))
        #expect(!AgentScrollRules.isStuck(distanceToBottom: 120.5))
        #expect(!AgentScrollRules.isStuck(distanceToBottom: 2000))
        // 弹性滚动会让距离出现负数：那也是贴着。
        #expect(AgentScrollRules.isStuck(distanceToBottom: -30))
    }

    // MARK: 更早的回合接在前面

    @Test("更早的回合接在前面：原来的第一个回合是要留在原位的那个")
    func aPrependedList() {
        #expect(AgentScrollRules.prependedAnchor(previous: turns("c", "d"), now: turns("a", "b", "c", "d")) == "c")
    }

    @Test("新回合接在后面、什么都没变：不是接在前面")
    func appendedOrUnchanged() {
        #expect(AgentScrollRules.prependedAnchor(previous: turns("a", "b"), now: turns("a", "b", "c")) == nil)
        #expect(AgentScrollRules.prependedAnchor(previous: turns("a", "b"), now: turns("a", "b")) == nil)
    }

    @Test("原来是空的、或整份换了（互相没有共同的回合）：是新内容，不是更早的消息")
    func aWholeNewList() {
        #expect(AgentScrollRules.prependedAnchor(previous: [], now: turns("a")) == nil)
        #expect(AgentScrollRules.prependedAnchor(previous: turns("x", "y"), now: turns("a", "b")) == nil)
        #expect(AgentScrollRules.prependedAnchor(previous: turns("a"), now: []) == nil)
    }

    // MARK: 差异分行

    private func edit(_ diff: String, kind: AgentFileEdit.Kind = .update) -> AgentFileEdit {
        AgentFileEdit(path: "/srv/app/main.go", kind: kind, diff: diff)
    }

    private func kinds(_ edit: AgentFileEdit) -> [AgentDiffLine.Kind] {
        AgentDiff.lines(of: edit).map(\.kind)
    }

    @Test("修改：文件头、位置行、加上的、删掉的、没动的各是各的")
    func classifiesAnUpdate() {
        let diff =
            "--- a/main.go\n+++ b/main.go\n@@ -1,3 +1,3 @@\n package main\n-var a = 1\n+var a = 2\n\\ No newline at end of file\n"
        #expect(
            AgentDiff.lines(of: edit(diff)) == [
                .init(text: "--- a/main.go", kind: .header),
                .init(text: "+++ b/main.go", kind: .header),
                .init(text: "@@ -1,3 +1,3 @@", kind: .hunk),
                .init(text: " package main", kind: .context),
                .init(text: "-var a = 1", kind: .removed),
                .init(text: "+var a = 2", kind: .added),
                .init(text: "\\ No newline at end of file", kind: .hunk),
            ])
    }

    @Test("位置行之后以 +++ 或 --- 开头的行是内容，不是文件头")
    func headerLookalikesInsideAHunkAreContent() {
        let diff = "@@ -1,2 +1,2 @@\n--- SQL 注释\n+++ 新的注释\n"
        #expect(kinds(edit(diff)) == [.hunk, .removed, .added])
    }

    @Test("新增与删除的文件给的是内容而不是差异：以 + 或 - 开头的行不上色")
    func addedAndDeletedFilesStayPlain() {
        let content = "# 标题\n- 一\n- 二\n+ 三\n"
        #expect(kinds(edit(content, kind: .add)) == [.context, .context, .context, .context])
        #expect(kinds(edit(content, kind: .delete)) == [.context, .context, .context, .context])
        // 内容里恰好有 `@@` 开头的行也不能把它当差异。
        #expect(kinds(edit("@@ 笔记\n- 一\n", kind: .add)) == [.context, .context])
    }

    @Test("修改但没有位置行：不知道怎么分，原样不上色")
    func anUpdateWithoutHunks() {
        #expect(kinds(edit("-a\n+b\n")) == [.context, .context])
    }

    @Test("Windows 换行也能分；末尾的换行不多出一个空行；空的差异没有行")
    func lineEndings() {
        #expect(kinds(edit("@@ -1 +1 @@\r\n-a\r\n+b\r\n")) == [.hunk, .removed, .added])
        #expect(AgentDiff.lines(of: edit("@@ -1 +1 @@\n-a\n+b\n\n")).count == 4)
        #expect(AgentDiff.lines(of: edit("")).isEmpty)
    }
}
