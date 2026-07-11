import SwiftUI

enum PanelScreen {
    case main
    case wallet
    case settings
}

struct PopoverView: View {
    @Bindable var store: PortfolioStore
    @State private var screen: PanelScreen = .main
    // Height of the regular content, so subscreens keep the panel the
    // same size and controls don't jump under the cursor.
    @State private var mainHeight: CGFloat = 0

    private var pinnedHeight: CGFloat? { mainHeight > 0 ? mainHeight : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !store.hasWallet || screen == .wallet {
                WalletEntryView(store: store, screen: $screen)
                    .frame(minHeight: pinnedHeight, alignment: .top)
            } else if screen == .settings {
                SettingsView(store: store, screen: $screen)
                    .frame(minHeight: pinnedHeight, alignment: .top)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HeaderView(store: store)
                    Divider()
                    if store.snapshot != nil {
                        StatsRow(store: store)
                        Divider()
                    }
                    positionList
                    Divider()
                    FooterView(store: store, screen: $screen)
                }
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) {
                    mainHeight = $0
                }
            }
        }
        .frame(width: 336)
        .background {
            ZStack {
                VisualEffectBackground()
                Color.black.opacity(0.75)
            }
            .ignoresSafeArea()
        }
        .task { await store.refresh() }
        .onDisappear { store.resetSimulation(animated: false) }
    }

    private func simBinding(for coin: String) -> Binding<Double> {
        Binding(
            get: { store.simOffsets[coin] ?? 0 },
            set: { store.setSimOffset(coin, $0) }
        )
    }

    @ViewBuilder
    private var positionList: some View {
        if let error = store.errorMessage, store.snapshot == nil {
            ContentUnavailableView {
                Label("Can't Reach Hyperliquid", systemImage: "wifi.slash")
            } description: {
                Text(error)
            }
            .padding(.vertical, 8)
        } else if store.snapshot == nil {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
        } else if store.positions.isEmpty {
            ContentUnavailableView {
                Label("No Open Positions", systemImage: "moon.zzz")
            } description: {
                Text("You're flat. Enjoy the quiet.")
            }
            .padding(.vertical, 8)
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(store.positions) { position in
                        PositionRow(
                            position: position,
                            simOffset: simBinding(for: position.coin),
                            showScrubber: store.showSimulation
                        )
                        if position.id != store.positions.last?.id {
                            Divider().padding(.leading, 16)
                        }
                    }
                }
            }
            .frame(
                // Keep at least two positions fully visible before scrolling.
                minHeight: CGFloat(min(store.positions.count, 2)) * 98,
                maxHeight: 392
            )
        }
    }
}

private struct HeaderView: View {
    let store: PortfolioStore
    @State private var breathing = false
    @State private var hoveringLogo = false

    // How far the PnL dims on each update; small enough to feel like a
    // breath, not a blink.
    private static let breathDip = 0.90
    private static let breathHalf = 0.6

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            headerText
            Spacer(minLength: 8)
            if let logo = onboardingLogo {
                Image(nsImage: logo)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 22)
                    .opacity(hoveringLogo ? 1.0 : 0.75)
                    .scaleEffect(hoveringLogo ? 1.06 : 1.0)
                    .animation(.easeInOut(duration: 0.28), value: hoveringLogo)
                    .onHover { hoveringLogo = $0 }
            }
        }
        .padding(16)
    }

    private var headerText: some View {
        let displayTotal = store.isSimulating
            ? store.simulatedTotal : store.totalUnrealizedPnl
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("Unrealized PnL")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if store.isSimulating {
                    Button {
                        store.resetSimulation()
                    } label: {
                        Text("Reset simulation")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color.sim, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Back to live prices")
                }
            }
            // Fixed height so the chip appearing never reflows the header.
            .frame(height: 17, alignment: .leading)

            Text(Format.signedDollars(displayTotal))
                .font(.system(size: 28, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(store.isSimulating ? Color.sim : Color(white: 0.93))
                .contentTransition(.numericText(value: displayTotal))
                .animation(.default, value: displayTotal)
                .opacity(breathing ? Self.breathDip : 1.0)
                .onChange(of: store.lastUpdated) {
                    withAnimation(.easeInOut(duration: Self.breathHalf)) {
                        breathing = true
                    }
                    withAnimation(
                        .easeInOut(duration: Self.breathHalf).delay(Self.breathHalf)
                    ) {
                        breathing = false
                    }
                }

            HStack(spacing: 4) {
                if let marginUsed = store.marginUsed {
                    Text("Margin \(Format.dollars(marginUsed))")
                    Text("·")
                    Text("^[\(store.positions.count) position](inflect: true)")
                }
                if let updated = store.lastUpdated {
                    Text("·")
                    if let error = store.errorMessage {
                        Text("fetch failed · upd \(updated, style: .relative) ago")
                            .foregroundStyle(Color.loss)
                            .help(error)
                    } else {
                        Text("upd \(updated, style: .relative) ago")
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }
}

private struct StatsRow: View {
    let store: PortfolioStore

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            StatCell(
                title: "Today",
                value: store.dayPnl.map(Format.signedDollars)
            )
            Divider()
            StatCell(
                title: "Funding (Today)",
                value: store.dayFunding.map(Format.signedDollars)
            )
            Divider()
            StatCell(
                title: "Net Notional",
                value: store.totalNotional.map(Format.dollars)
            )
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

private struct StatCell: View {
    let title: String
    let value: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(value ?? "—")
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Color(white: 0.80))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct FooterView: View {
    @Bindable var store: PortfolioStore
    @Binding var screen: PanelScreen

    var body: some View {
        HStack(spacing: 3) {
            BarAction(help: "Change wallet") {
                screen = .wallet
            } label: {
                Text(Format.shortAddress(store.wallet))
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            BarAction(help: "Settings") {
                screen = .settings
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            BarDivider()

            BarAction(help: "Refresh now", shortcut: "r") {
                Task { await store.refresh() }
            } label: {
                HStack(spacing: 4) {
                    Text("Refresh")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Keycap("⌘")
                    Keycap("R")
                }
            }

            BarDivider()

            BarAction(help: "Quit Spotter", shortcut: "q") {
                NSApp.terminate(nil)
            } label: {
                HStack(spacing: 4) {
                    Text("Quit")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Keycap("⌘")
                    Keycap("Q")
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.25))
    }
}

private struct BarAction<Label: View>: View {
    let help: String
    var shortcut: KeyEquivalent?
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    init(
        help: String,
        shortcut: KeyEquivalent? = nil,
        action: @escaping () -> Void,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.help = help
        self.shortcut = shortcut
        self.action = action
        self.label = label
    }

    var body: some View {
        let button = Button(action: action) {
            label()
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 6)
                .frame(height: 26)
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverHighlight()
        .help(help)

        if let shortcut {
            button.keyboardShortcut(shortcut, modifiers: .command)
        } else {
            button
        }
    }
}

private struct Keycap: View {
    let symbol: String

    init(_ symbol: String) { self.symbol = symbol }

    var body: some View {
        Text(symbol)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(minWidth: 10)
            .padding(.horizontal, 3)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(.white.opacity(0.12))
            )
    }
}

private struct BarDivider: View {
    var body: some View {
        Rectangle()
            .fill(.white.opacity(0.12))
            .frame(width: 1, height: 14)
    }
}

private struct HoverHighlight: ViewModifier {
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(.white.opacity(hovering ? 0.13 : 0))
            )
            .onHover { hovering = $0 }
    }
}

private extension View {
    func hoverHighlight() -> some View { modifier(HoverHighlight()) }
}

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        // Resolve the material dark even in light mode, so bright windows
        // behind the panel can't wash out the content.
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

@MainActor
private let onboardingLogo: NSImage? = Bundle.main
    .url(forResource: "spotter-cat", withExtension: "svg")
    .flatMap { NSImage(contentsOf: $0) }

private struct WalletEntryView: View {
    @Bindable var store: PortfolioStore
    @Binding var screen: PanelScreen
    @State private var draft = ""

    private var isValid: Bool { HyperliquidClient.isValidAddress(draft) }

    private var trimmedDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)

            if let logo = onboardingLogo {
                Image(nsImage: logo)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 84)
            }
            Text("Spotter")
                .font(.system(size: 17, weight: .semibold))
                .padding(.top, 8)
            Text("See less. Miss nothing.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)

            Spacer(minLength: 20)

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                Text("Paste your Hyperliquid wallet address to start tracking positions.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                TextField("0x…", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .font(.body.monospaced())
                    .onSubmit(save)

                HStack(spacing: 8) {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(trimmedDraft, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .disabled(trimmedDraft.isEmpty)
                    .help("Copy address")

                    Button {
                        if let url = URL(string: "https://app.hyperliquid.xyz/explorer/address/\(trimmedDraft.lowercased())") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                    }
                    .disabled(!isValid)
                    .help("Open in Hyperliquid explorer")

                    Spacer()

                    if store.hasWallet {
                        Button("Cancel") { screen = .main }
                            .keyboardShortcut(.cancelAction)
                    }
                    Button("Track Wallet", action: save)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!isValid)
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 16)
        }
        .frame(minHeight: 320)
        .onAppear { draft = store.wallet }
    }

    private func save() {
        guard isValid else { return }
        store.wallet = trimmedDraft
        screen = .main
    }
}
