import AppKit
let out = CommandLine.arguments[1]
for (name, px) in [("16x16",16),("16x16@2x",32),("32x32",32),("32x32@2x",64),("128x128",128),("128x128@2x",256),("256x256",256),("256x256@2x",512),("512x512",512),("512x512@2x",1024)] {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let box = NSRect(x: s*0.1, y: s*0.1, width: s*0.8, height: s*0.8)
    NSColor(srgbRed: 0.11, green: 0.12, blue: 0.15, alpha: 1).setFill()
    NSBezierPath(roundedRect: box, xRadius: s*0.18, yRadius: s*0.18).fill()
    let p = NSBezierPath(); p.lineWidth = s*0.075; p.lineCapStyle = .round
    p.move(to: NSPoint(x: s*0.25, y: s*0.36))
    p.curve(to: NSPoint(x: s*0.75, y: s*0.64), controlPoint1: NSPoint(x: s*0.42, y: s*0.95), controlPoint2: NSPoint(x: s*0.52, y: s*0.05))
    NSColor(srgbRed: 1, green: 0.23, blue: 0.19, alpha: 1).setStroke(); p.stroke()
    NSColor(srgbRed: 1, green: 0.8, blue: 0, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: s*0.69, y: s*0.58, width: s*0.12, height: s*0.12)).fill()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
