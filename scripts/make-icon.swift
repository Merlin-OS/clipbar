// Dessine l'icône de ClipBar : une pile de copies, la plus récente devant.
// Usage : swift scripts/make-icon.swift <dossier.iconset>
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func draw(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let scale = CGFloat(pixels) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)

    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(starting: color(0x0B5D52), ending: color(0x18A07F))!.draw(in: tile, angle: 90)

    func card(_ rect: NSRect, _ fill: NSColor, shadow: Bool = false) {
        NSGraphicsContext.saveGraphicsState()
        if shadow {
            let s = NSShadow()
            s.shadowColor = color(0x04302A, 0.45)
            s.shadowBlurRadius = 36 * scale
            s.shadowOffset = NSSize(width: 0, height: -12 * scale)
            s.set()
        }
        fill.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 48, yRadius: 48).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
    card(NSRect(x: 338, y: 420, width: 348, height: 370), color(0xFFFFFF, 0.32))
    card(NSRect(x: 304, y: 330, width: 416, height: 400), color(0xFFFFFF, 0.55))
    card(NSRect(x: 268, y: 228, width: 488, height: 432), color(0xFFFDF7), shadow: true)

    func line(y: CGFloat, width: CGFloat, _ fill: NSColor) {
        fill.setFill()
        NSBezierPath(roundedRect: NSRect(x: 334, y: y, width: width, height: 44), xRadius: 22, yRadius: 22).fill()
    }
    line(y: 548, width: 356, color(0xF2A33A))
    line(y: 440, width: 300, color(0x0B5D52, 0.35))
    line(y: 332, width: 210, color(0x0B5D52, 0.35))

    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(pixels: size).write(to: output.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(pixels: size * 2).write(to: output.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
