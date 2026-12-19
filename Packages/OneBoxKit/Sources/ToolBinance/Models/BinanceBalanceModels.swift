import Foundation

// 字段与 Web 的 `modules/binance/types.ts`（`WalletBalance`、`AccountBalance`、`BalanceReply`）、
// 后端 `backend/internal/modules/binance/balance.go` 与云服务的 `GET /v1/balance` 逐项一致；金额是十进制字符串，不转 float。

/// BinanceWalletBalance 是钱包余额接口里的一项。
public struct BinanceWalletBalance: Sendable, Equatable, Decodable {
    public let walletName: String
    public let activate: Bool
    public let balance: String

    enum CodingKeys: String, CodingKey {
        case walletName = "wallet_name"
        case activate
        case balance
    }
}

/// BinanceAccountBalance 是 USDT 计价的钱包总余额与各钱包明细。
public struct BinanceAccountBalance: Sendable, Equatable, Decodable {
    public let quoteAsset: String
    public let total: String
    public let observedAt: Int64
    public let wallets: [BinanceWalletBalance]

    enum CodingKeys: String, CodingKey {
        case quoteAsset = "quote_asset"
        case total
        case observedAt = "observed_at"
        case wallets
    }

    public init(
        quoteAsset: String, total: String, observedAt: Int64, wallets: [BinanceWalletBalance]
    ) {
        self.quoteAsset = quoteAsset
        self.total = total
        self.observedAt = observedAt
        self.wallets = wallets
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        quoteAsset = try c.decode(String.self, forKey: .quoteAsset)
        total = try c.decode(String.self, forKey: .total)
        observedAt = try c.decodeIfPresent(Int64.self, forKey: .observedAt) ?? 0
        wallets = try c.decodeIfPresent([BinanceWalletBalance].self, forKey: .wallets) ?? []
    }
}

/// BinanceBalanceReply 是 `GET /api/binance/balance` 的回应；失败时 balance 为 nil，原因在 error 里。
public struct BinanceBalanceReply: Sendable, Equatable, Decodable {
    public let balance: BinanceAccountBalance?
    public let error: String

    public init(balance: BinanceAccountBalance?, error: String) {
        self.balance = balance
        self.error = error
    }

    enum CodingKeys: String, CodingKey {
        case balance
        case error
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        balance = try c.decodeIfPresent(BinanceAccountBalance.self, forKey: .balance)
        error = try c.decodeIfPresent(String.self, forKey: .error) ?? ""
    }
}
