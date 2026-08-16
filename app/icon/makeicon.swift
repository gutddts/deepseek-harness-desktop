import AppKit

// Generates the DeepSeek Harness app icon: rounded-rect gradient + "DS" monogram,
// writes AppIcon.iconset PNGs (headless, no window server needed).

let iconSetDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("AppIcon.iconset", isDirectory: true)
try? FileManager.default.removeItem(at: iconSetDir)
try FileManager.default.createDirectory(at: iconSetDir, withIntermediateDirectories: true)

let names: [(size: Int, file: String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]

let top = NSColor(calibratedRed: 0.30, green: 0.42, blue: 0.99, alpha: 1)   // #4D6BFE
let bottom = NSColor(calibratedRed: 0.07, green: 0.10, blue: 0.20, alpha: 1) // dark navy

for entry in names {
    let s = CGFloat(entry.size)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                     pixelsWide: entry.size,
                                     pixelsHigh: entry.size,
                                     bitsPerSample: 8,
                                     samplesPerPixel: 4,
                                     hasAlpha: true,
                                     isPlanar: false,
                                     colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0,
                                     bitsPerPixel: 0) else { continue }
    rep.size = NSSize(width: s, height: s)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let rect = NSRect(x: 0, y: 0, width: s, height: s)
    let corner = s * 0.2237
    let shape = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)
    if let gradient = NSGradient(starting: top, ending: bottom) {
        gradient.draw(in: shape, angle: -70)
    }

    // Subtle inner highlight at the top.
    let highlight = NSBezierPath(roundedRect: rect.insetBy(dx: s * 0.05, dy: s * 0.05),
                                 xRadius: corner * 0.7, yRadius: corner * 0.7)
    NSColor(calibratedWhite: 1, alpha: 0.08).setStroke()
    highlight.lineWidth = max(1, s * 0.012)
    highlight.stroke()

    // "DS" monogram.
    let text = "DS" as NSString
    let fontSize = s * 0.42
    let font = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.white,
        .kern: -fontSize * 0.06,
    ]
    let textSize = text.size(withAttributes: attrs)
    let textRect = NSRect(x: (s - textSize.width) / 2,
                          y: (s - textSize.height) / 2,
                          width: textSize.width,
                          height: textSize.height)
    text.draw(in: textRect, withAttributes: attrs)

    NSGraphicsContext.restoreGraphicsState()

    guard let png = rep.representation(using: .png, properties: [:]) else {
        fputs("failed to encode \(entry.file)\n", stderr)
        continue
    }
    let out = iconSetDir.appendingPathComponent(entry.file)
    try png.write(to: out)
    print("wrote \(entry.file)")
}

print("done")
