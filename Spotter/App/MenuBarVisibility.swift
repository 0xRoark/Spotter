import AppKit

@MainActor
enum MenuBarVisibility {
    private static let suppressKey = "suppressHiddenWarning"

    /// Whether our status item is actually visible, or nil if it can't be
    /// determined. A full menu bar (notch overflow) reports offscreen.
    static func statusItemOnscreen() -> Bool? {
        guard let windows = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        let pid = ProcessInfo.processInfo.processIdentifier
        let statusBarLayer = 25
        for window in windows {
            guard let owner = window[kCGWindowOwnerPID as String] as? pid_t,
                  owner == pid,
                  let layer = window[kCGWindowLayer as String] as? Int,
                  layer == statusBarLayer
            else { continue }
            return (window[kCGWindowIsOnscreen as String] as? Bool) ?? false
        }
        return nil
    }

    /// One-time (suppressible) warning when the status item exists but macOS
    /// hid it because the menu bar is full.
    static func warnIfHidden() {
        guard statusItemOnscreen() == false,
              !UserDefaults.standard.bool(forKey: suppressKey) else { return }

        let alert = NSAlert()
        alert.messageText = "Spotter Is Hidden"
        alert.informativeText = """
        Your menu bar is full, so macOS hid Spotter — likely under the notch.

        Free up space by quitting a menu bar app or ⌘-dragging icons you need less toward the left. Then ⌘-drag Spotter next to the clock so it stays visible.
        """
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Don't warn me again"
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        if alert.suppressionButton?.state == .on {
            UserDefaults.standard.set(true, forKey: suppressKey)
        }
    }

    /// Shown when the user opens the app while it is already running and
    /// nothing visible happens (menu-bar-only app).
    static func showAlreadyRunningNotice() {
        if statusItemOnscreen() == false {
            warnIfHidden()
            return
        }
        let alert = NSAlert()
        alert.messageText = "Spotter Is Already Running"
        alert.informativeText = "Look for its PnL readout in the menu bar, near the top-right of your screen. Click it to see your positions."
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
