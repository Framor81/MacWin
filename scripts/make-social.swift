// Draws the GitHub social preview (1280 x 640): icon, name and tagline beside the Library screenshot.
// Usage: swift scripts/make-social.swift ICON.png SCREENSHOT.jpg OUTPUT.png
import AppKit

let args = CommandLine.arguments
let icon = NSImage(contentsOfFile: args[1])!
let shot = NSImage(contentsOfFile: args[2])!
let width = 1280.0, height = 640.0

func text(_ string: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, at point: NSPoint, width: CGFloat) {
    let style = NSMutableParagraphStyle()
    style.lineSpacing = 4
    NSAttributedString(string: string, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: style,
    ]).draw(with: NSRect(x: point.x, y: point.y, width: width, height: 400), options: [.usesLineFragmentOrigin])
}

let image = NSImage(size: NSSize(width: width, height: height), flipped: true) { rect in
    NSGradient(starting: NSColor(red: 0.10, green: 0.11, blue: 0.22, alpha: 1),
               ending: NSColor(red: 0.03, green: 0.03, blue: 0.07, alpha: 1))!.draw(in: rect, angle: 90)

    // Screenshot on the right, cropped by the canvas edge, with a soft shadow.
    let shotWidth = 760.0, shotHeight = shotWidth * shot.size.height / shot.size.width
    let shotRect = NSRect(x: 560, y: (height - shotHeight) / 2, width: shotWidth, height: shotHeight)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.6)
    shadow.shadowBlurRadius = 40
    shadow.set()
    let clip = NSBezierPath(roundedRect: shotRect, xRadius: 18, yRadius: 18)
    NSColor.black.setFill()
    clip.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    clip.addClip()
    shot.draw(in: shotRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()

    icon.draw(in: NSRect(x: 64, y: 120, width: 104, height: 104), from: .zero, operation: .sourceOver, fraction: 1,
              respectFlipped: true, hints: nil)
    text("MacWin", size: 72, weight: .heavy, color: .white, at: NSPoint(x: 64, y: 240), width: 480)
    text("Play the Windows Steam games you own on your Mac.", size: 30, weight: .semibold,
         color: NSColor(white: 0.92, alpha: 1), at: NSPoint(x: 64, y: 340), width: 460)
    text("Free  ·  Open source  ·  Apple Silicon", size: 22, weight: .medium,
         color: NSColor(red: 0.62, green: 0.65, blue: 1, alpha: 1), at: NSPoint(x: 64, y: 470), width: 480)
    return true
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[3]))
