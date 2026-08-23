import AppKit

let size = 1024.0
let image = NSImage(size: NSSize(width: size, height: size))

image.lockFocus()

let rect = NSRect(x: 0, y: 0, width: size, height: size)
let cornerRadius = size * 0.225
let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)

let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 1.0, green: 0.62, blue: 0.13, alpha: 1.0),
    NSColor(calibratedRed: 0.93, green: 0.36, blue: 0.09, alpha: 1.0)
])
gradient?.draw(in: path, angle: -90)

let config = NSImage.SymbolConfiguration(pointSize: size * 0.52, weight: .semibold)
if let symbol = NSImage(systemSymbolName: "bolt.horizontal.circle.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(config) {
    let symbolSize = symbol.size
    let origin = NSPoint(x: (size - symbolSize.width) / 2, y: (size - symbolSize.height) / 2)

    let context = NSGraphicsContext.current
    context?.saveGraphicsState()
    NSColor.white.set()
    let tinted = NSImage(size: symbolSize)
    tinted.lockFocus()
    symbol.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1.0)
    NSColor.white.set()
    NSRect(origin: .zero, size: symbolSize).fill(using: .sourceAtop)
    tinted.unlockFocus()
    tinted.draw(at: origin, from: .zero, operation: .sourceOver, fraction: 1.0)
    context?.restoreGraphicsState()
}

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    fatalError("Failed to render icon")
}

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
try png.write(to: URL(fileURLWithPath: outputPath))
print("Wrote \(outputPath)")
