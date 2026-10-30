// Renders Echo's app icon (1024×1024 PNG) with CoreGraphics.
// Usage: swift scripts/make-icon.swift Assets/AppIcon-1024.png
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.dropFirst().first ?? "AppIcon-1024.png"

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

// macOS icon grid: 824pt squircle centered on a 1024 canvas.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let squircle = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Drop shadow under the tile.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 26, color: rgb(0x000000, 0.35))
ctx.addPath(squircle)
ctx.setFillColor(rgb(0x1A1A1A))
ctx.fillPath()
ctx.restoreGState()

// Tile body: ink with a soft top light, like a lacquered surface.
ctx.saveGState()
ctx.addPath(squircle)
ctx.clip()
let ink = CGGradient(colorsSpace: space, colors: [rgb(0x2A2A28), rgb(0x141414)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(ink, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
ctx.restoreGState()

// Waveform in cream: a voice that trails off into its echo (bars fade to the right).
// The tallest bar is lavender, the one accent.
let heights: [CGFloat] = [0.30, 0.58, 0.88, 1.0, 0.72, 0.48, 0.30]
let alphas: [CGFloat] = [1, 1, 1, 1, 0.8, 0.55, 0.32]
let barWidth: CGFloat = 58, gap: CGFloat = 34, maxHeight: CGFloat = 430
let totalWidth = CGFloat(heights.count) * barWidth + CGFloat(heights.count - 1) * gap
let startX = (size - totalWidth) / 2

for (i, h) in heights.enumerated() {
    let height = maxHeight * h
    let rect = CGRect(x: startX + CGFloat(i) * (barWidth + gap), y: (size - height) / 2, width: barWidth, height: height)
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
    ctx.setFillColor(i == 3 ? rgb(0xF0D7FF) : rgb(0xFFFFEB, alphas[i]))
    ctx.fillPath()
}

// Fine edge highlight.
ctx.addPath(CGPath(roundedRect: tile.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 184, cornerHeight: 184, transform: nil))
ctx.setStrokeColor(rgb(0xFFFFFF, 0.08))
ctx.setLineWidth(3)
ctx.strokePath()

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Wrote \(out)")
