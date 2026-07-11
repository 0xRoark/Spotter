import SwiftUI

extension Color {
    /// PnL accents with stronger contrast than the system green/red,
    /// tuned separately for dark and light appearances.
    static let gain = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.33, green: 0.76, blue: 0.50, alpha: 1)
            : NSColor(red: 0.00, green: 0.55, blue: 0.28, alpha: 1)
    })

    static let loss = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 1.00, green: 0.36, blue: 0.40, alpha: 1)
            : NSColor(red: 0.80, green: 0.10, blue: 0.16, alpha: 1)
    })

    static func pnl(_ value: Double) -> Color {
        value < 0 ? .loss : .gain
    }

    /// Simulation accent: everything hypothetical turns amber, keeping it
    /// distinct from the live green/red grammar.
    static let sim = Color(red: 0.94, green: 0.69, blue: 0.32)
}
