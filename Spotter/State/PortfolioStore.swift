import Foundation
import Observation

@MainActor
@Observable
final class PortfolioStore {
    private static let walletKey = "walletAddress"
    private static let displayModeKey = "menuBarDisplayMode"
    private static let showSimulationKey = "showSimulationControls"
    private static let pollInterval: Duration = .seconds(10)

    private(set) var snapshot: PortfolioSnapshot?
    private(set) var dayPnl: Double?
    private(set) var dayFunding: Double?
    private(set) var lastUpdated: Date?
    private(set) var errorMessage: String?

    var wallet: String {
        didSet {
            UserDefaults.standard.set(wallet, forKey: Self.walletKey)
            snapshot = nil
            dayPnl = nil
            dayFunding = nil
            lastUpdated = nil
            errorMessage = nil
            simOffsets = [:]
            restartPolling()
        }
    }

    var displayMode: MenuBarDisplayMode {
        didSet {
            UserDefaults.standard.set(displayMode.rawValue, forKey: Self.displayModeKey)
        }
    }

    var showSimulation: Bool {
        didSet {
            UserDefaults.standard.set(showSimulation, forKey: Self.showSimulationKey)
            if !showSimulation { resetSimulation(animated: false) }
        }
    }

    private let client = HyperliquidClient()
    private var pollTask: Task<Void, Never>?

    init() {
        wallet = UserDefaults.standard.string(forKey: Self.walletKey) ?? ""
        displayMode = UserDefaults.standard.string(forKey: Self.displayModeKey)
            .flatMap(MenuBarDisplayMode.init(rawValue:)) ?? .full
        showSimulation = UserDefaults.standard
            .object(forKey: Self.showSimulationKey) as? Bool ?? true
        restartPolling()
    }

    var hasWallet: Bool { HyperliquidClient.isValidAddress(wallet) }

    var positions: [Position] {
        (snapshot?.positions ?? [])
            .sorted { abs($0.unrealizedPnl) > abs($1.unrealizedPnl) }
    }

    var totalUnrealizedPnl: Double {
        positions.reduce(0) { $0 + $1.unrealizedPnl }
    }

    var marginUsed: Double? { snapshot?.totalMarginUsed }

    /// What-if price offsets per coin, in percent. Empty = live data.
    var simOffsets: [String: Double] = [:]
    private var simResetTask: Task<Void, Never>?

    var isSimulating: Bool {
        simOffsets.values.contains { $0 != 0 }
    }

    var simulatedTotal: Double {
        positions.reduce(0) {
            $0 + $1.simulatedPnl(offsetPercent: simOffsets[$1.coin] ?? 0)
        }
    }

    /// Lingering "recently scrubbed" state: stays lit while simulating and
    /// for a few seconds after the last touch, extended by every use.
    private(set) var scrubGlow = false
    private var glowTask: Task<Void, Never>?

    /// True only while the user is actively moving a scrubber.
    private(set) var isScrubbing = false
    /// Smoothed drag speed in percent/second — how hard the user is
    /// working the control.
    private(set) var scrubVelocity: Double = 0
    private var lastScrubAt: TimeInterval?
    private var scrubStopTask: Task<Void, Never>?

    /// User is scrubbing: interrupt any reset animation in flight.
    func setSimOffset(_ coin: String, _ value: Double) {
        simResetTask?.cancel()
        let previous = simOffsets[coin] ?? 0
        simOffsets[coin] = value
        extendGlow()
        markScrubbing(delta: abs(value - previous))
    }

    private func markScrubbing(delta: Double) {
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastScrubAt {
            let dt = max(0.004, now - last)
            scrubVelocity = scrubVelocity * 0.65 + (delta / dt) * 0.35
        }
        lastScrubAt = now

        isScrubbing = true
        scrubStopTask?.cancel()
        scrubStopTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            isScrubbing = false
            scrubVelocity = 0
            lastScrubAt = nil
        }
    }

    private func extendGlow() {
        scrubGlow = true
        glowTask?.cancel()
        glowTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            if !isSimulating { scrubGlow = false }
        }
    }

    /// Eases every offset back to zero so the rulers glide home and the
    /// totals roll down instead of jumping.
    func resetSimulation(animated: Bool = true) {
        simResetTask?.cancel()
        // Reset means back to live: the glow ends immediately.
        glowTask?.cancel()
        scrubGlow = false
        guard animated, isSimulating else {
            simOffsets = [:]
            return
        }
        simResetTask = Task { @MainActor in
            while simOffsets.values.contains(where: { abs($0) > 0.05 }),
                  !Task.isCancelled {
                for (coin, value) in simOffsets {
                    simOffsets[coin] = value * 0.72
                }
                try? await Task.sleep(for: .milliseconds(16))
            }
            if !Task.isCancelled { simOffsets = [:] }
        }
    }

    /// Total notional position as reported by the exchange (sum of
    /// absolute position values across longs and shorts, all dexes).
    var totalNotional: Double? { snapshot?.totalNtlPos }

    var menuBarTitle: String {
        guard hasWallet else { return "SP" }
        guard snapshot != nil else { return "SP …" }
        return Format.menuBarPnl(totalUnrealizedPnl, mode: displayMode)
    }

    /// Builder-dex names, refreshed at most hourly — new dexes are rare.
    private var builderDexNames: [String] = []
    private var builderDexesFetchedAt: Date?

    private func currentBuilderDexNames() async -> [String] {
        if let fetched = builderDexesFetchedAt,
           Date.now.timeIntervalSince(fetched) < 3600 {
            return builderDexNames
        }
        if let names = try? await client.perpDexNames() {
            builderDexNames = names
            builderDexesFetchedAt = .now
        }
        return builderDexNames
    }

    func refresh() async {
        guard hasWallet else { return }
        do {
            // Stats are secondary: fetch them concurrently, tolerate failure.
            async let dayPnlRequest = client.dayPnl(user: wallet)
            async let dayFundingRequest = client.dayFunding(user: wallet)

            // Main dex is required; builder dexes (xyz, …) are best-effort.
            async let mainRequest = client.clearinghouseState(user: wallet)
            let builders = await currentBuilderDexNames()
            let main = try await mainRequest

            var positions = main.assetPositions.map(\.position)
            var margin = main.marginSummary.totalMarginUsed
            var notional = main.marginSummary.totalNtlPos

            await withTaskGroup(of: ClearinghouseState?.self) { group in
                for dex in builders {
                    let client = self.client
                    let wallet = self.wallet
                    group.addTask {
                        try? await client.clearinghouseState(user: wallet, dex: dex)
                    }
                }
                for await state in group {
                    guard let state else { continue }
                    positions += state.assetPositions.map(\.position)
                    margin += state.marginSummary.totalMarginUsed
                    notional += state.marginSummary.totalNtlPos
                }
            }

            snapshot = PortfolioSnapshot(
                positions: positions,
                totalMarginUsed: margin,
                totalNtlPos: notional
            )
            lastUpdated = .now
            errorMessage = nil

            // Drop what-if offsets for positions that no longer exist.
            simOffsets = simOffsets.filter { coin, _ in
                positions.contains { $0.coin == coin }
            }

            dayPnl = try? await dayPnlRequest
            dayFunding = try? await dayFundingRequest
        } catch is CancellationError {
            // Poll loop was torn down; nothing to report.
        } catch let error as URLError where error.code == .cancelled {
            // Same, surfaced through URLSession.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func restartPolling() {
        pollTask?.cancel()
        guard hasWallet else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }
}
