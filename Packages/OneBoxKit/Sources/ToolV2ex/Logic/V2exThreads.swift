import Foundation

/// V2exReplyRow 是回复树按深度优先摊平后的一行：带上缩进要用的深度。
public struct V2exReplyRow: Sendable, Equatable {
    public let reply: TopicReply
    public let depth: Int

    public init(reply: TopicReply, depth: Int) {
        self.reply = reply
        self.depth = depth
    }
}

/// V2exThreads 把后端给的平铺回复按 `parent_id` 组成树再按楼层升序摊平，逐条对应 Web 的 `threads.ts`。
public enum V2exThreads {
    private struct MutableNode {
        let reply: TopicReply
        var children: [Int] = []
    }

    /// rows 先按楼层、编号升序；只有已经出现过的父节点才认作父节点，脏数据里的环、指向未来或自己的父节点都退回顶层。
    public static func rows(_ replies: [TopicReply]) -> [V2exReplyRow] {
        let sorted = replies.sorted { lhs, rhs in
            if lhs.floor != rhs.floor { return lhs.floor < rhs.floor }
            return lhs.id < rhs.id
        }
        var nodes: [MutableNode] = []
        nodes.reserveCapacity(sorted.count)
        var indexByID: [Int: Int] = [:]
        var roots: [Int] = []

        for (index, reply) in sorted.enumerated() {
            nodes.append(MutableNode(reply: reply))
            if reply.parentID > 0, reply.parentID != reply.id, let parentIndex = indexByID[reply.parentID] {
                nodes[parentIndex].children.append(index)
            } else {
                roots.append(index)
            }
            indexByID[reply.id] = index
        }

        var result: [V2exReplyRow] = []
        result.reserveCapacity(sorted.count)
        // 迭代展开，不用递归：回复链可以很长，递归会把栈用光。
        var stack: [(index: Int, depth: Int)] = roots.reversed().map { ($0, 0) }
        while let current = stack.popLast() {
            let node = nodes[current.index]
            result.append(V2exReplyRow(reply: node.reply, depth: current.depth))
            for child in node.children.reversed() {
                stack.append((child, current.depth + 1))
            }
        }
        return result
    }
}
