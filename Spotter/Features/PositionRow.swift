import SwiftUI

struct PositionRow: View {
    let position: Position
    @Binding var simOffset: Double
    let showScrubber: Bool

    private var simPnl: Double {
        position.simulatedPnl(offsetPercent: simOffset)
    }

    private var simMark: Double? {
        position.markPrice.map { $0 * (1 + simOffset / 100) }
    }

    /// Where liquidation sits on the ruler, as a % move from mark.
    private var liqOffsetPercent: Double? {
        guard let liq = position.liquidationPx,
              let mark = position.markPrice, mark > 0 else { return nil }
        return (liq / mark - 1) * 100
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(position.displayCoin)
                            .font(.system(size: 12, weight: .semibold))
                        SideBadge(position: position)
                        if let dex = position.dexName {
                            Text(dex)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    detailLine
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    Text(Format.signedDollars(simPnl))
                        .font(.body.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.pnl(simPnl))
                        .contentTransition(.numericText(value: simPnl))
                        .animation(.default, value: simPnl)
                    Text(Format.signedPercent(roe))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            if showScrubber {
                PriceScrubber(offset: $simOffset, liqOffset: liqOffsetPercent)
                    .padding(.vertical, 7)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, showScrubber ? 3 : 10)
    }

    private var roe: Double {
        position.marginUsed > 0 ? simPnl / position.marginUsed : position.returnOnEquity
    }

    private var detailLine: Text {
        var base = Format.dollars(position.positionValue)
        if let entry = position.entryPx {
            base += " • \(Format.price(entry))"
        }
        guard let mark = simMark else { return Text(base) }
        return Text(base + " · ")
            + Text("mkt \(Format.price(mark))")
                .foregroundStyle(simOffset != 0 ? Color.sim : .secondary)
    }
}

private struct SideBadge: View {
    let position: Position

    private var accent: Color { position.isLong ? .gain : .loss }

    var body: some View {
        Text("\(position.leverage.value)× \(position.isLong ? "Long" : "Short")")
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(accent.opacity(0.15), in: Capsule())
            .foregroundStyle(accent)
    }
}

/// Tuning-dial price scrubber: the tick strip moves under a fixed amber
/// needle. One tick = 1%, heavy tick every 5%, labels every 10%, ±30%.
struct PriceScrubber: View {
    @Binding var offset: Double
    /// % move at which the position liquidates; drawn as a red marker.
    var liqOffset: Double?

    private static let pxPerPercent: CGFloat = 9
    private static let range: ClosedRange<Double> = -100...100

    @State private var dragAnchor: Double?
    @State private var snapTask: Task<Void, Never>?

    var body: some View {
        Canvas { context, size in
            let cx = size.width / 2
            let visible = Double(cx / Self.pxPerPercent)
            let lo = Int((offset - visible).rounded(.down))
            let hi = Int((offset + visible).rounded(.up))

            for percent in lo...hi {
                let x = cx + (CGFloat(percent) - CGFloat(offset)) * Self.pxPerPercent
                guard x > 2, x < size.width - 2 else { continue }
                let edge = abs(x - cx) / cx
                let alpha = max(0.04, 1 - pow(edge, 1.4) * 0.94)
                let major = percent % 5 == 0
                let tickHeight: CGFloat = major ? 11 : 6
                context.fill(
                    Path(CGRect(x: x - 0.5, y: 18 - tickHeight, width: 1, height: tickHeight)),
                    with: .color(.white.opacity(major ? alpha * 0.5 : alpha * 0.22))
                )
                if percent % 10 == 0 {
                    let label = percent == 0 ? "0"
                        : percent > 0 ? "+\(percent)" : "−\(abs(percent))"
                    context.draw(
                        Text(label)
                            .font(.system(size: 8))
                            .foregroundStyle(.white.opacity(alpha * 0.32)),
                        at: CGPoint(x: x, y: 25)
                    )
                }
            }

            // Liquidation marker: a red needle at the % move that wipes
            // the position.
            if let liq = liqOffset {
                let x = cx + (CGFloat(liq) - CGFloat(offset)) * Self.pxPerPercent
                if x > 2, x < size.width - 2 {
                    context.fill(
                        Path(roundedRect: CGRect(x: x - 0.5, y: 0, width: 1, height: 19),
                             cornerRadius: 0.5),
                        with: .color(.loss.opacity(0.85))
                    )
                }
            }

            // Center needle: white at rest, full amber while simulating.
            let engaged = offset != 0 || dragAnchor != nil
            context.fill(
                Path(roundedRect: CGRect(x: cx - 0.5, y: 0, width: 1, height: 19),
                     cornerRadius: 0.5),
                with: .color(engaged ? .sim : .white)
            )
        }
        .frame(height: 32)
        .contentShape(Rectangle())
        .gesture(drag)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                snapTask?.cancel()
                let anchor = dragAnchor ?? offset
                dragAnchor = anchor
                let proposed = anchor - Double(value.translation.width) / Double(Self.pxPerPercent)
                let clamped = min(Self.range.upperBound, max(Self.range.lowerBound, proposed))
                if Int((clamped / 5).rounded()) != Int((offset / 5).rounded()) {
                    NSHapticFeedbackManager.defaultPerformer
                        .perform(.alignment, performanceTime: .now)
                }
                offset = clamped
            }
            .onEnded { _ in
                dragAnchor = nil
                if abs(offset) < 0.6 { snapToZero() }
            }
    }

    private func snapToZero() {
        snapTask?.cancel()
        snapTask = Task { @MainActor in
            while abs(offset) > 0.05, !Task.isCancelled {
                offset *= 0.72
                try? await Task.sleep(for: .milliseconds(16))
            }
            if !Task.isCancelled { offset = 0 }
        }
    }
}
