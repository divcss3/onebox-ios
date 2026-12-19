import Foundation

/// BinanceKlineStore 把每个周期读过的 K 线留在内存里：折叠后再展开、切到别的周期再切回来，都先拿它画，只补最新的几根。
/// 对应 Web 的 `klines.ts`，合并的规则逐条一致。数组是值，交出去的副本不会被之后的合并改动。
@MainActor
final class BinanceKlineStore {
    /// maxKept 是每个周期最多留多少根，和 OneBox 内存里留的、Web 里留的一样多。
    static let maxKept = 600

    private var activeSymbol = ""
    private var kept: [BinanceKlineInterval: [BinanceCandle]] = [:]

    /// candles 是内存里 `interval` 的 K 线（按开盘时间升序）；还没读过就是空的。
    func candles(for interval: BinanceKlineInterval) -> [BinanceCandle] {
        kept[interval] ?? []
    }

    /// reset 换合约时清空缓存，避免上一张图的 K 线并进新合约。
    func reset(symbol: String) {
        activeSymbol = symbol
        kept = [:]
    }

    /// load 读 `interval` 的 K 线并入内存，回的是合并后的全部。
    /// 内存里已有的话只读「最后一根起」的几根：最后一根往往还没收盘，所以连它一起重读，新版本换掉旧的。
    /// 回来的第一根不是它（页面睡了一阵，中间漏了几根），就整段重读：图上不能有断层，均线也不能跨过断层去算。
    /// 读取失败时抛出原错误，内存保持原样。
    func load(
        symbol: String, _ interval: BinanceKlineInterval, using api: any BinanceKlineAPI
    ) async throws -> [BinanceCandle] {
        if symbol != activeSymbol {
            activeSymbol = symbol
            kept = [:]
        }
        guard let last = kept[interval]?.last else {
            return keep(interval, try await api.klines(symbol: symbol, interval: interval, from: nil).candles)
        }
        let tail = try await api.klines(symbol: symbol, interval: interval, from: last.openTime).candles
        guard let first = tail.first, let end = tail.last else { return candles(for: interval) }
        if first.openTime != last.openTime {
            return keep(interval, try await api.klines(symbol: symbol, interval: interval, from: nil).candles)
        }
        // 等回应期间可能已有另一次读取先回来，所以合并进的是此刻的内存；晚到的旧回应不能把更新的数据盖回去。
        let have = candles(for: interval)
        if end.openTime < (have.last?.openTime ?? 0) { return have }
        return keep(interval, have.filter { $0.openTime < first.openTime } + tail)
    }

    private func keep(_ interval: BinanceKlineInterval, _ candles: [BinanceCandle]) -> [BinanceCandle] {
        let next = Array(candles.suffix(Self.maxKept))
        kept[interval] = next
        return next
    }
}
