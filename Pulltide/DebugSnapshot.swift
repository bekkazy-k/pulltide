#if DEBUG
import AppKit

/// Saves the app's own views as PNG files. It needs no screen recording permission.
enum DebugSnapshot {
    static func save(to directory: String, name: String) {
        // The status item is a window of this app too.
        for (index, window) in NSApp.windows.enumerated() where window.isVisible && window.frame.width > 200 {
            // The window frame uses system materials, which this method cannot draw.
            guard let view = window.contentView,
                  let image = NSBitmapImageRep(
                      bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * 2,
                      pixelsHigh: Int(view.bounds.height) * 2, bitsPerSample: 8, samplesPerPixel: 4,
                      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
                  ) else { continue }
            image.size = view.bounds.size
            view.cacheDisplay(in: view.bounds, to: image)
            let file = URL(filePath: directory).appending(path: "\(name)-\(index).png")
            try? image.representation(using: .png, properties: [:])?.write(to: file)
        }
    }
}
#endif
