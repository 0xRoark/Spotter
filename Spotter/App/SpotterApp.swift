import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Give the status item a moment to settle before checking visibility.
        Task {
            try? await Task.sleep(for: .seconds(4))
            MenuBarVisibility.warnIfHidden()
        }
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication, hasVisibleWindows: Bool
    ) -> Bool {
        MenuBarVisibility.showAlreadyRunningNotice()
        return false
    }
}

@main
struct SpotterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = PortfolioStore()

    var body: some Scene {
        MenuBarExtra {
            PopoverView(store: store)
        } label: {
            // MenuBarExtra ignores .font on Text labels, so render the
            // title as a template image to control its size.
            Image(nsImage: Self.labelImage(for: store.menuBarTitle))
        }
        .menuBarExtraStyle(.window)
    }

    private struct MenuIcon {
        let image: NSImage
        /// Tight bounds of the visible content, in image points, so SVGs
        /// with padded canvases still render at full size.
        let contentRect: CGRect
        var aspect: CGFloat { contentRect.width / max(contentRect.height, 1) }
    }

    private static let catIcon: MenuIcon? = {
        guard let url = Bundle.main.url(forResource: "spotter-cat", withExtension: "svg"),
              let image = NSImage(contentsOf: url),
              let bounds = opaqueBounds(of: image)
        else { return nil }
        return MenuIcon(image: image, contentRect: bounds)
    }()

    /// Rasterizes the image at a small sample size and returns the bounding
    /// box of non-transparent pixels, converted back to image points.
    private static func opaqueBounds(of image: NSImage) -> CGRect? {
        let sample = 256
        guard image.size.width > 0, image.size.height > 0,
              let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: sample, pixelsHigh: sample,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0
              ),
              let context = NSGraphicsContext(bitmapImageRep: rep)
        else { return nil }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: CGRect(x: 0, y: 0, width: sample, height: sample))
        NSGraphicsContext.restoreGraphicsState()

        guard let data = rep.bitmapData else { return nil }
        let bytesPerRow = rep.bytesPerRow
        var minX = sample, minY = sample, maxX = -1, maxY = -1
        for row in 0..<sample {
            for col in 0..<sample {
                if data[row * bytesPerRow + col * 4 + 3] > 12 {
                    minX = min(minX, col); maxX = max(maxX, col)
                    minY = min(minY, row); maxY = max(maxY, row)
                }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }

        let scaleX = image.size.width / CGFloat(sample)
        let scaleY = image.size.height / CGFloat(sample)
        // Bitmap rows are top-down; image points are bottom-up.
        return CGRect(
            x: CGFloat(minX) * scaleX,
            y: CGFloat(sample - 1 - maxY) * scaleY,
            width: CGFloat(maxX - minX + 1) * scaleX,
            height: CGFloat(maxY - minY + 1) * scaleY
        )
    }

    private static func labelImage(for text: String) -> NSImage {
        let attributed = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
                .foregroundColor: NSColor.black,
            ]
        )
        let textSize = attributed.size()
        let iconHeight: CGFloat = 15
        let iconGap: CGFloat = 4
        let iconWidth: CGFloat = (catIcon?.aspect).map { iconHeight * $0 } ?? 0
        let hasIcon = iconWidth > 0

        let width = ceil(iconWidth + (hasIcon ? iconGap : 0) + textSize.width)
        let height = max(ceil(textSize.height), iconHeight)
        let image = NSImage(
            size: CGSize(width: width, height: height),
            flipped: false
        ) { rect in
            if hasIcon, let icon = catIcon {
                icon.image.draw(
                    in: CGRect(
                        x: 0, y: (rect.height - iconHeight) / 2,
                        width: iconWidth, height: iconHeight
                    ),
                    from: icon.contentRect,
                    operation: .sourceOver,
                    fraction: 1
                )
            }
            attributed.draw(at: CGPoint(
                x: hasIcon ? iconWidth + iconGap : 0,
                y: (rect.height - textSize.height) / 2
            ))
            return true
        }
        // Template images are tinted by the system to match the menu bar;
        // the white cat and black text both read from the alpha channel.
        image.isTemplate = true
        return image
    }
}
