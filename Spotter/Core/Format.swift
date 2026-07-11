import Foundation

enum MenuBarDisplayMode: String, CaseIterable {
    case full
    case compact
    case symbol

    var label: String {
        switch self {
        case .full: "Full  (▲$1,53k)"
        case .compact: "Compact  (▲1,53k)"
        case .symbol: "Arrow only  (▲)"
        }
    }
}

enum Format {
    /// "$1,234" for large values, "$12.34" below $1,000.
    /// Always "$" prefix regardless of locale currency style.
    static func dollars(_ value: Double) -> String {
        let fractionDigits = abs(value) >= 1_000 ? 0 : 2
        let sign = value < 0 ? "−" : ""
        return sign + "$" + abs(value).formatted(
            .number.precision(.fractionLength(fractionDigits))
        )
    }

    /// "+$1,234" / "−$56.78". Uses a true minus sign for optical alignment.
    static func signedDollars(_ value: Double) -> String {
        let sign = value < 0 ? "−" : "+"
        return sign + dollars(abs(value))
    }

    /// Menu bar title. Full: "▲$1,53k", compact: "▲1,53k", symbol: "▲".
    /// Direction comes from the arrow, so no +/− sign. Three-digit
    /// abbreviations drop the fraction ("▼$157k") to cap width.
    static func menuBarPnl(_ value: Double, mode: MenuBarDisplayMode) -> String {
        let arrow = value < 0 ? "▼" : "▲"
        switch mode {
        case .symbol:
            return arrow
        case .compact:
            return arrow + abbreviated(abs(value))
        case .full:
            return arrow + "$" + abbreviated(abs(value))
        }
    }

    private static func abbreviated(_ magnitude: Double) -> String {
        func units(_ scaled: Double, _ suffix: String) -> String {
            let fraction = scaled >= 100 ? 0 : 2
            return scaled.formatted(.number.precision(.fractionLength(0...fraction))) + suffix
        }
        return switch magnitude {
        case 1_000_000...: units(magnitude / 1_000_000, "M")
        case 1_000...: units(magnitude / 1_000, "k")
        default: magnitude.formatted(.number.precision(.fractionLength(0)))
        }
    }

    /// Adaptive price: "$61,712" / "$142.35" / "$0.000123" for sub-$1 coins.
    static func price(_ value: Double) -> String {
        let magnitude = abs(value)
        if magnitude >= 1 { return dollars(value) }
        return "$" + magnitude.formatted(.number.precision(.significantDigits(3)))
    }

    /// "+12.4%" / "−3.1%"
    static func signedPercent(_ fraction: Double) -> String {
        let sign = fraction < 0 ? "−" : "+"
        return sign + abs(fraction).formatted(
            .percent.precision(.fractionLength(1))
        )
    }

    /// "0x1234…abcd"
    static func shortAddress(_ address: String) -> String {
        guard address.count > 12 else { return address }
        return "\(address.prefix(6))…\(address.suffix(4))"
    }
}
