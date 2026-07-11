# HyperBar --- Product Vision

## Vision

**See less. Miss nothing.**

HyperBar is a native macOS menu bar companion for Hyperliquid traders.

It is not another trading terminal or portfolio tracker. Its goal is to
reduce the need to constantly check Hyperliquid by providing ambient
awareness.

> Don't stare at charts. Stay aware.

## Design Principles

### Native First

-   SwiftUI
-   SF Pro
-   SF Symbols
-   Native materials & vibrancy
-   Native controls
-   No crypto aesthetic

### Motion is the Product

-   Smooth menu expansion
-   Animated PnL counters
-   Animated sparklines
-   Interactive scenario slider
-   Gentle hover states
-   Apple-like 200--300ms animations

### Calm Interface

Reduce anxiety instead of increasing it. No flashing UI. Quiet,
meaningful notifications only.

## Three Questions

1.  Where am I? (PnL, positions, funding)
2.  What if? (Scenario simulation)
3.  Do I need to care? (Meaningful alerts)

## MVP

-   Live menu bar PnL
-   Expanded CleanMyMac-inspired popover
-   Position cards with sparklines
-   PnL Forecast / What If ladder

## User Flow

Install → Paste Hyperliquid wallet → Done.

No login. No backend. No cloud sync.

## Freemium

Free: - One wallet - Live PnL - Position cards - Sparklines

Pro: - Multiple wallets - Faster refresh - Advanced simulations -
Historical PnL - Notifications - Customization

## Tech Stack

-   SwiftUI
-   MenuBarExtra
-   Swift Charts/custom sparklines
-   URLSession
-   Codable
-   async/await
-   UserDefaults
-   SwiftData (future)
-   MVVM
-   Hyperliquid public API

## Inspiration

Interaction: - CleanMyMac - Raycast - macOS Control Center

Visual: - Apple Stocks - Things 3 - Fantastical

## North Star

A calm, native trading companion that lets users stop refreshing charts
while staying aware of what matters.
