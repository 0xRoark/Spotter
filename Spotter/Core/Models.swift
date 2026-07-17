import Foundation

// Hyperliquid encodes all numeric values as JSON strings.
extension KeyedDecodingContainer {
    func hlDouble(_ key: Key) throws -> Double {
        let raw = try decode(String.self, forKey: key)
        guard let value = Double(raw) else {
            throw DecodingError.dataCorruptedError(
                forKey: key, in: self,
                debugDescription: "Expected numeric string, got \"\(raw)\""
            )
        }
        return value
    }

    func hlDoubleIfPresent(_ key: Key) throws -> Double? {
        guard let raw = try decodeIfPresent(String.self, forKey: key) else { return nil }
        return Double(raw)
    }
}

struct ClearinghouseState: Decodable {
    let assetPositions: [AssetPosition]
    let marginSummary: MarginSummary
}

/// Positions and totals merged across the main dex and all builder dexes.
struct PortfolioSnapshot {
    let positions: [Position]
    let totalMarginUsed: Double
    let totalNtlPos: Double
}

struct MarginSummary: Decodable {
    let totalNtlPos: Double
    let totalMarginUsed: Double

    enum CodingKeys: String, CodingKey {
        case totalNtlPos, totalMarginUsed
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalNtlPos = try c.hlDouble(.totalNtlPos)
        totalMarginUsed = try c.hlDouble(.totalMarginUsed)
    }
}

struct AssetPosition: Decodable {
    let position: Position
}

struct Position: Decodable, Identifiable {
    let coin: String
    /// Signed size: positive = long, negative = short.
    let szi: Double
    let entryPx: Double?
    let positionValue: Double
    let unrealizedPnl: Double
    let returnOnEquity: Double
    let liquidationPx: Double?
    let marginUsed: Double
    let leverage: Leverage

    var id: String { coin }
    var isLong: Bool { szi >= 0 }

    /// Builder-dex assets arrive as "xyz:AAPL"; the main dex has no prefix.
    var dexName: String? {
        guard let idx = coin.firstIndex(of: ":") else { return nil }
        return String(coin[..<idx])
    }

    var displayCoin: String {
        guard let idx = coin.firstIndex(of: ":") else { return coin }
        return String(coin[coin.index(after: idx)...])
    }

    /// Current mark price, derived from notional value and size.
    var markPrice: Double? {
        szi != 0 ? positionValue / abs(szi) : nil
    }

    /// PnL if the mark price moved by `offsetPercent` (linear perp math).
    func simulatedPnl(offsetPercent: Double) -> Double {
        guard offsetPercent != 0, let mark = markPrice else { return unrealizedPnl }
        return unrealizedPnl + szi * mark * offsetPercent / 100
    }

    enum CodingKeys: String, CodingKey {
        case coin, szi, entryPx, positionValue, unrealizedPnl
        case returnOnEquity, liquidationPx, marginUsed, leverage
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        coin = try c.decode(String.self, forKey: .coin)
        szi = try c.hlDouble(.szi)
        entryPx = try c.hlDoubleIfPresent(.entryPx)
        positionValue = try c.hlDouble(.positionValue)
        unrealizedPnl = try c.hlDouble(.unrealizedPnl)
        returnOnEquity = try c.hlDouble(.returnOnEquity)
        liquidationPx = try c.hlDoubleIfPresent(.liquidationPx)
        marginUsed = try c.hlDouble(.marginUsed)
        leverage = try c.decode(Leverage.self, forKey: .leverage)
    }
}

struct Leverage: Decodable {
    let value: Int
}

// The portfolio endpoint returns [["day", {...}], ["week", {...}], ...].
struct PortfolioResponse: Decodable {
    let periods: [(name: String, period: PortfolioPeriod)]

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var result: [(String, PortfolioPeriod)] = []
        while !container.isAtEnd {
            var pair = try container.nestedUnkeyedContainer()
            let name = try pair.decode(String.self)
            let period = try pair.decode(PortfolioPeriod.self)
            result.append((name, period))
        }
        periods = result
    }
}

struct PortfolioPeriod: Decodable {
    let pnlHistory: [TimePoint]
}

// History points are [timestampMs, "value"] pairs; the timestamp is
// consumed but not kept.
struct TimePoint: Decodable {
    let value: Double

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        _ = try container.decode(Double.self)
        let raw = try container.decode(String.self)
        guard let parsed = Double(raw) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Expected numeric string, got \"\(raw)\""
            )
        }
        value = parsed
    }
}
