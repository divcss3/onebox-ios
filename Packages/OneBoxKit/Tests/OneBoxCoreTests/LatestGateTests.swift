import Testing

@testable import OneBoxCore

@Suite("LatestGate")
struct LatestGateTests {
    @Test("刚领到的票是最新的")
    func theFirstTicketIsCurrent() {
        let gate = LatestGate()

        #expect(gate.isCurrent(gate.begin()))
    }

    @Test("再领一张之后，旧票作废：晚到的旧响应不能盖掉新的")
    func aNewerTicketRetiresTheOlderOne() {
        let gate = LatestGate()
        let old = gate.begin()
        let new = gate.begin()

        #expect(!gate.isCurrent(old))
        #expect(gate.isCurrent(new))
    }

    @Test("invalidate 让所有已领的票作废，之后新领的仍然有效")
    func invalidateRetiresEveryTicket() {
        let gate = LatestGate()
        let ticket = gate.begin()

        gate.invalidate()

        #expect(!gate.isCurrent(ticket))
        #expect(gate.isCurrent(gate.begin()))
    }

    @Test("两个闸门互不相干")
    func gatesAreIndependent() {
        let first = LatestGate()
        let second = LatestGate()
        let ticket = first.begin()

        _ = second.begin()
        _ = second.begin()

        #expect(first.isCurrent(ticket))
    }

    @Test("多个任务同时领票，只有一张最后是最新的")
    func exactlyOneTicketSurvivesConcurrentUse() async {
        let gate = LatestGate()

        let tickets = await withTaskGroup(of: LatestGate.Ticket.self) { group in
            for _ in 0..<200 { group.addTask { gate.begin() } }
            var all: [LatestGate.Ticket] = []
            for await ticket in group { all.append(ticket) }
            return all
        }

        #expect(tickets.filter(gate.isCurrent).count == 1)
    }
}
