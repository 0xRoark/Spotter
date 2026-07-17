import Foundation

struct HyperliquidClient: Sendable {
    enum ClientError: LocalizedError {
        case badStatus(Int)
        case missingData

        var errorDescription: String? {
            switch self {
            case .badStatus(let code): "Hyperliquid returned HTTP \(code)"
            case .missingData: "Hyperliquid response was missing expected data"
            }
        }
    }

    private let endpoint = URL(string: "https://api.hyperliquid.xyz/info")!

    static func isValidAddress(_ address: String) -> Bool {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 42, trimmed.hasPrefix("0x") else { return false }
        return trimmed.dropFirst(2).allSatisfy(\.isHexDigit)
    }

    /// Perp positions for one dex. `dex: nil` = Hyperliquid's main dex;
    /// HIP-3 builder dexes (e.g. "xyz") hold separate positions.
    func clearinghouseState(user: String, dex: String? = nil) async throws -> ClearinghouseState {
        var body: [String: Any] = ["type": "clearinghouseState", "user": normalize(user)]
        if let dex { body["dex"] = dex }
        let data = try await post(body)
        return try JSONDecoder().decode(ClearinghouseState.self, from: data)
    }

    /// Names of all HIP-3 builder-deployed perp dexes (main dex excluded).
    func perpDexNames() async throws -> [String] {
        struct Dex: Decodable { let name: String }
        let data = try await post(["type": "perpDexs"])
        // The array's first element is null (the main dex).
        let dexs = try JSONDecoder().decode([Dex?].self, from: data)
        return dexs.compactMap { $0?.name }
    }

    /// PnL over the trailing day, from the portfolio history endpoint.
    func dayPnl(user: String) async throws -> Double {
        let data = try await post(["type": "portfolio", "user": normalize(user)])
        let response = try JSONDecoder().decode(PortfolioResponse.self, from: data)
        let day = response.periods.first { $0.name == "perpDay" }
            ?? response.periods.first { $0.name == "day" }
        guard let history = day?.period.pnlHistory,
              let first = history.first, let last = history.last
        else { throw ClientError.missingData }
        return last.value - first.value
    }

    /// Net funding paid/received over the trailing 24h.
    func dayFunding(user: String) async throws -> Double {
        let dayAgoMs = Int((Date.now.timeIntervalSince1970 - 86_400) * 1000)
        let data = try await post([
            "type": "userFunding",
            "user": normalize(user),
            "startTime": dayAgoMs,
        ])
        struct FundingEvent: Decodable {
            struct Delta: Decodable { let usdc: String }
            let delta: Delta
        }
        let events = try JSONDecoder().decode([FundingEvent].self, from: data)
        return events.reduce(0) { $0 + (Double($1.delta.usdc) ?? 0) }
    }

    private func normalize(_ user: String) -> String {
        user.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func post(_ body: [String: Any]) async throws -> Data {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw ClientError.badStatus(http.statusCode)
        }
        return data
    }
}
