<div align="center">
  <img src="Spotter/spotter-cat.svg" width="88" alt="Spotter">
  <h1>Spotter</h1>
  <p><strong>See less. Miss nothing.</strong></p>
  <p>A native macOS menu bar app that keeps your Hyperliquid PnL in the corner of your eye — one glance, always current, no chart to overthink.</p>
</div>

---

Spotter shows your live unrealized PnL right in the Mac menu bar. Click it for a calm popover with your positions, and drag any position to **simulate a price move** — watch your whole book re-price under your finger before the market makes it real.

Built for swing traders who hold multi-week positions and don't need a full trading terminal open 95% of the time.

## Why it's different

- **Ambient, not attention-grabbing.** One number in the menu bar. No flashing, no noise, no doom-scroll.
- **What-if scrubber.** Drag a position ±100% and see position and total PnL react live, with liquidation marked in red.
- **Multi-dex.** Tracks the main Hyperliquid perp dex *and* HIP-3 builder dexes (Trade.xyz and others) — stock and crypto positions in one view.
- **Private by architecture.** Read-only. No login, no keys, no backend, no analytics. A public address goes in, numbers come out — and the app talks to exactly one server: Hyperliquid's public API. The source is right here if you'd rather read it than trust it.

## Install

```
brew install kostya0x/spotter/spotter
```

**First launch:** macOS will ask you to confirm an app it didn't notarize (it's open source, not paid through Apple's program). Open **System Settings → Privacy & Security → Open Anyway** — one time, and you're set.

Then paste any Hyperliquid address — your own, or anyone else's — and your PnL lands in the menu bar.

## Requirements

- macOS 14 (Sonoma) or later
- Apple Silicon

## Build from source

```
git clone https://github.com/kostya0x/spotter.git
cd spotter
open Spotter.xcodeproj    # ⌘R in Xcode, or:
xcodebuild -scheme Spotter -configuration Release build
```

No dependencies, no package manager — everything is Apple's own frameworks (SwiftUI, `MenuBarExtra`, `URLSession`). Sandboxed with network-client access only.

## Privacy

Spotter stores your wallet address in local `UserDefaults` and nothing else. It makes no network calls except to `api.hyperliquid.xyz`. There is no telemetry, no crash reporting, no account. Verify it yourself — that's the point of the source being open.

## License

[MIT](LICENSE) © Kostya0x

<div align="center"><sub>Built by one trader and a very nervous cat.</sub></div>
