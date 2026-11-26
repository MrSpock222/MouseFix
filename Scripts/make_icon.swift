// Renders the app icon into an .iconset folder. Usage: swift Scripts/make_icon.swift <output.iconset>
import AppKit

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset")
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func render(size: Int) -> Data? {
    let s = CGFloat(size)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // macOS icon grid: ~80% body with rounded corners
    let inset = s * 0.1
    let body = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let radius = body.width * 0.225
    let path = NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius)

    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = s * 0.025
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    NSColor.white.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()

    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.36, green: 0.78, blue: 1.0, alpha: 1),
        NSColor(calibratedRed: 0.13, green: 0.42, blue: 0.96, alpha: 1),
        NSColor(calibratedRed: 0.35, green: 0.25, blue: 0.85, alpha: 1),
    ])
    gradient?.draw(in: path, angle: -70)

    // Mouse symbol
    let config = NSImage.SymbolConfiguration(pointSize: s * 0.42, weight: .regular)
        .applying(.init(paletteColors: [.white]))
    if let symbol = NSImage(systemSymbolName: "computermouse.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(config) {
        let symSize = symbol.size
        let rect = NSRect(x: (s - symSize.width) / 2, y: (s - symSize.height) / 2 - s * 0.01,
                          width: symSize.width, height: symSize.height)
        let symShadow = NSShadow()
        symShadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
        symShadow.shadowBlurRadius = s * 0.02
        symShadow.shadowOffset = NSSize(width: 0, height: -s * 0.008)
        NSGraphicsContext.saveGraphicsState()
        symShadow.set()
        symbol.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let variants: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, size) in variants {
    if let data = render(size: size) {
        try data.write(to: outDir.appendingPathComponent("\(name).png"))
    }
}
print("Wrote \(variants.count) icons to \(outDir.path)")
