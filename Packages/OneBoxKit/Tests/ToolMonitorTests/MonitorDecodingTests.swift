import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// 夹具 JSON 的形状抄自后端的 `types.go`；这里证明每个字段都落到对应的属性上，而不是被默默丢掉。
struct MonitorDecodingTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    private func decode<Value: Decodable>(_ type: Value.Type, _ name: String) throws -> Value {
        try Fixture.decode(Envelope<Value>.self, from: "monitor/\(name)").data
    }

    @Test("默认快照：主机、处理器、内存、网络、磁盘的每个字段都解出来")
    func decodeSnapshot() throws {
        let snapshot = try decode(Snapshot.self, "snapshot.json")
        #expect(snapshot.time == 1_796_695_199)
        #expect(snapshot.age == 1)
        #expect(snapshot.host.hostname == "box-demo")
        #expect(snapshot.host.os == "linux")
        #expect(snapshot.host.platform == "debian")
        #expect(snapshot.host.platformVersion == "12.7")
        #expect(snapshot.host.kernel == "6.1.0-example")
        #expect(snapshot.host.arch == "x86_64")
        #expect(snapshot.host.virtualization.isEmpty)
        #expect(snapshot.host.uptime == 1_234_567)

        #expect(snapshot.cpu.model == "Example CPU @ 3.00GHz")
        #expect(snapshot.cpu.physicalCores == 4)
        #expect(snapshot.cpu.logicalCores == 8)
        #expect(snapshot.cpu.usage == 23.4)
        #expect(snapshot.cpu.user == 15.1)
        #expect(snapshot.cpu.system == 8.3)
        #expect(snapshot.cpu.perCore.count == 8)
        #expect(snapshot.cpu.perCore.first == 31.2)
        #expect(snapshot.cpu.load == [0.42, 0.55, 0.61])
        #expect(snapshot.cpu.temperature == 47.3)

        #expect(snapshot.memory.total == 16 * gib)
        #expect(snapshot.memory.used == 6_963_200_000)
        #expect(snapshot.memory.cache == 3_221_225_472)
        #expect(snapshot.memory.free == 6_995_443_712)
        #expect(snapshot.memory.percent == 40.5)
        #expect(snapshot.memory.swapTotal == 2 * gib)
        #expect(snapshot.memory.swapUsed == 128 * mib)
        #expect(snapshot.memory.swapPercent == 6.3)

        #expect(snapshot.network.rxRate == 2_621_440)
        #expect(snapshot.network.txRate == 327_680)
        #expect(snapshot.network.rxTotal == 482 * gib)
        #expect(snapshot.network.txTotal == 93 * gib)
        #expect(snapshot.network.tcpEstablished == 87)
        #expect(snapshot.network.interfaces.map(\.name) == ["eth0", "docker0", "wlan0"])
        let eth0 = try #require(snapshot.network.interfaces.first)
        #expect(eth0.up)
        #expect(eth0.addresses == ["192.0.2.10/24", "2001:db8::10/64"])
        #expect(eth0.mac == "00:00:5e:00:53:01")
        #expect(eth0.mtu == 1500)
        #expect(eth0.counted)
        #expect(eth0.rxRate == 2_621_440)
        #expect(eth0.txRate == 327_680)
        #expect(eth0.rxTotal == 482 * gib)
        #expect(eth0.txTotal == 93 * gib)
        let wlan0 = try #require(snapshot.network.interfaces.last)
        #expect(!wlan0.up)
        #expect(wlan0.addresses.isEmpty)
        #expect(wlan0.mac.isEmpty)
        #expect(!wlan0.counted)

        #expect(snapshot.disk.readRate == 20_480)
        #expect(snapshot.disk.writeRate == 153_600)
        #expect(snapshot.disk.readIops == 3.2)
        #expect(snapshot.disk.writeIops == 28.7)
        #expect(snapshot.disk.partitions.map(\.mount) == ["/boot/efi", "/", "/data"])
        let root = try #require(snapshot.disk.partitions.dropFirst().first)
        #expect(root.device == "/dev/sda2")
        #expect(root.fstype == "ext4")
        #expect(root.total == 457 * gib)
        #expect(root.used == 187 * gib)
        #expect(root.free == 247 * gib)
        #expect(root.percent == 43.1)
        #expect(root.inodePercent == 7.4)
        #expect(snapshot.disk.partitions.first?.inodePercent == nil)
    }

    @Test("采样停滞的快照：age 是 42 秒")
    func decodeStaleSnapshot() throws {
        let snapshot = try decode(Snapshot.self, "snapshot-stale.json")
        #expect(snapshot.age == 42)
        #expect(snapshot.time == 1_796_695_200 - 42)
    }

    @Test("没有传感器与读不到连接数时，对应字段是 nil 而不是 0")
    func nullableFieldsStayNil() throws {
        let snapshot = try makeSnapshot {
            $0.set("cpu.temperature", NSNull())
            $0.set("network.tcp_established", NSNull())
        }
        #expect(snapshot.cpu.temperature == nil)
        #expect(snapshot.network.tcpEstablished == nil)
    }

    @Test("缺字段的快照解不出来，而不是悄悄补默认值")
    func missingFieldsFail() {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(Snapshot.self, from: Data(#"{"time":1,"age":0}"#.utf8))
        }
    }

    @Test("四个范围的历史：步长、点数与最右一个点都对得上")
    func decodeHistories() throws {
        let cases: [(file: String, range: String, step: Int, count: Int)] = [
            ("history-live.json", "live", 1, 300),
            ("history-1h.json", "1h", 10, 360),
            ("history-24h.json", "24h", 60, 360),
            ("history-7d.json", "7d", 300, 360),
        ]
        for item in cases {
            let history = try decode(History.self, item.file)
            #expect(history.range == item.range)
            #expect(history.step == item.step)
            #expect(history.now == 1_796_695_200)
            #expect(history.points.count == item.count)
            // 右端按步长对齐：最后一个点落在服务器此刻所在的那一格上。
            #expect(history.points.last?.t == history.now - history.now % item.step)
            // 点按时间升序，相邻两点正好隔一个步长。
            let times = history.points.map(\.t)
            #expect(zip(times, times.dropFirst()).allSatisfy { $1 - $0 == item.step })
        }
    }

    @Test("历史上的点：十二个指标一个不丢")
    func decodeHistoryPoint() throws {
        let json = """
            {"t":100,"cpu":1.5,"user":2.5,"system":3.5,"mem":4.5,"cache":5.5,"swap":6.5,"rx":7.5,"tx":8.5,\
            "disk_read":9.5,"disk_write":10.5,"load1":11.5}
            """
        let point = try JSONDecoder().decode(HistoryPoint.self, from: Data(json.utf8))
        #expect(
            point
                == makePoint(
                    100, cpu: 1.5, user: 2.5, system: 3.5, mem: 4.5, cache: 5.5, swap: 6.5, rx: 7.5, tx: 8.5,
                    diskRead: 9.5, diskWrite: 10.5, load1: 11.5))
    }

    @Test("进程列表：总数、运行数、命中数与每一行")
    func decodeProcesses() throws {
        let list = try decode(ProcessList.self, "processes.json")
        #expect(list.total == 213)
        #expect(list.running == 2)
        #expect(list.matched == 213)
        #expect(list.processes.count == 20)
        let first = try #require(list.processes.first)
        #expect(first.pid == 1832)
        #expect(first.name == "onebox-server")
        #expect(first.user == "onebox")
        #expect(first.state == "sleep")
        #expect(first.cpu == 6.8)
        #expect(first.mem == 1.9)
        #expect(first.rss == 312 * mib)
        #expect(first.id == 1832)
        #expect(Set(list.processes.map(\.pid)).count == list.processes.count)
    }

    @Test("按内存排序、搜索、搜不到三份进程夹具都能解")
    func decodeProcessVariants() throws {
        let byMemory = try decode(ProcessList.self, "processes-mem.json")
        #expect(byMemory.processes.first?.name.hasPrefix("python3") == true)
        let found = try decode(ProcessList.self, "processes-search.json")
        #expect(found.matched == found.processes.count)
        #expect(found.matched < found.total)
        let none = try decode(ProcessList.self, "processes-empty.json")
        #expect(none.processes.isEmpty)
        #expect(none.matched == 0)
        #expect(none.total == 213)
    }

    @Test("范围与排序的取值就是接口的查询参数")
    func queryValues() {
        #expect(HistoryRange.allCases.map(\.rawValue) == ["live", "1h", "24h", "7d"])
        #expect(ProcessSort.allCases.map(\.rawValue) == ["cpu", "mem", "pid", "name"])
    }
}
