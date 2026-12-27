import AppKit
import SwiftUI

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "✓" : "✗ HATA:", what); if !ok { failures += 1 } }
func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

let suite = "local.drawonscreen.test.\(ProcessInfo.processInfo.processIdentifier)"
let store = UserDefaults(suiteName: suite)!          // gerçek ayarlara dokunmaz
Prefs.shared = Prefs(store: store)
let m = Model()
let win = OverlayPanel(screen: NSScreen.screens[0], model: m)   // ekrana hiç getirilmez
win.setFrame(NSRect(x: 0, y: 0, width: 1000, height: 640), display: false)
let c = win.canvas
m.settingsChanged = { c.settingsChanged() }

func render() -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1000, pixelsHigh: 640, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    c.cacheDisplay(in: c.bounds, to: rep); return rep
}
func alpha(_ p: CGPoint) -> CGFloat { render().colorAt(x: Int(p.x), y: Int(p.y))!.alphaComponent }
func drag(_ t: Tool, _ pts: [CGPoint], pressure: ((Int) -> CGFloat)? = nil, shift: Bool = false) {
    c.begin(t, at: pts[0], pressure: pressure?(0))
    for i in 1..<pts.count { c.move(to: pts[i], pressure: pressure?(i), shift: shift) }
    c.end()
}
func key(_ s: String, code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code)!
}

drag(.pen, (0...120).map { P(40 + CGFloat($0) * 3, 90 + 40 * sin(CGFloat($0) / 9)) }, pressure: { 0.05 + 0.95 * CGFloat($0) / 120 })
let pen = m.items[0]
check(pen.widths.last! > pen.widths.first! * 2, "basınç arttıkça çizgi kalınlaşıyor")
m.ink = 1; m.size = 2; drag(.highlighter, [P(40,180), P(150,182), P(300,178), P(400,180)])
m.ink = 2; m.size = 1; drag(.rect, [P(40,240), P(200,330)])
m.ink = 3; drag(.square, [P(230,240), P(320,300)])
let sq = m.items.last!.points; check(abs(sq[1].x - sq[0].x) == abs(sq[1].y - sq[0].y), "kare gerçekten kare")
m.ink = 0; drag(.ellipse, [P(350,240), P(500,330)])
m.ink = 4; drag(.line, [P(40,370), P(250,373)], shift: true)
check(abs(m.items.last!.points[1].y - 370) < 0.01, "Shift ile çizgi düzleşiyor")
m.ink = 1; drag(.arrow, [P(300,370), P(480,420)])

m.ink = 3; m.tool = .text
c.beginText(at: P(540, 60), existing: nil)
let ed = c.subviews.first as! TextEditor
ed.insertText("Merhaba ığüşöç", replacementRange: NSRange(location: NSNotFound, length: 0))
ed.keyDown(with: key("\r", code: 36, .shift))
ed.insertText("ikinci satır", replacementRange: NSRange(location: NSNotFound, length: 0))
ed.keyDown(with: key("\r", code: 36))
check(m.items.last!.text == "Merhaba ığüşöç\nikinci satır", "metin yazılıyor, Enter bitiriyor")
let textItem = m.items.last!
c.beginText(at: textItem.points[0], existing: textItem); c.commitText()
check(m.items.last! === textItem, "değişmeyen metin geçmişi kirletmiyor")

// Silgi
let n = m.items.count
check(alpha(P(120, 240)) > 0.9, "dikdörtgen kenarı görünüyor")
m.size = 1; drag(.eraser, [P(120,225), P(120,255)])
check(alpha(P(120, 240)) == 0 && alpha(P(60, 240)) > 0.9, "silgi yalnızca geçtiği yeri siliyor")
check(c.performKeyEquivalent(with: key("z", .control)) && m.items.count == n && alpha(P(120, 240)) > 0.9, "Ctrl+Z geri alıyor")
c.keyDown(with: key("y", .control)); check(alpha(P(120, 240)) == 0, "Ctrl+Y yineliyor")
let before = m.items.count
drag(.smartEraser, [P(120,232), P(120,248)]); check(m.items.count == before, "silinmiş boşluk akıllı silgiyi tetiklemiyor")
drag(.smartEraser, [P(275,280), P(276,281)]); check(m.items.count == before, "karenin boş içi akıllı silgiyi tetiklemiyor")
drag(.smartEraser, [P(200,270), P(420,270), P(420,350)])
check(m.items.count == before - 3, "akıllı silgi 3 şekli tek hareketle siliyor")
_ = c.performKeyEquivalent(with: key("z", .command)); check(m.items.count == before, "tek ⌘Z üçünü de geri getiriyor")
m.clear(); m.undo(); check(m.items.count == before, "temizleme geri alınıyor")

// Kaybolan kalem
let steps = m.undoStack.count
drag(.laser, [P(600,300), P(700,300), P(800,300)])
check(alpha(P(700,300)) > 0.9 && m.undoStack.count == steps, "kaybolan kalem görünüyor, geçmişe girmiyor")
RunLoop.main.run(until: Date().addingTimeInterval(1.75)); let half = alpha(P(700,300))
RunLoop.main.run(until: Date().addingTimeInterval(0.5))
check(half > 0.05 && half < 0.95 && alpha(P(700,300)) == 0, "solup kayboluyor")

// Tuşlar
c.keyDown(with: key("3")); c.keyDown(with: key("o")); c.keyDown(with: key("+"))
check(m.ink == 2 && m.tool == .ellipse && m.size == 2, "harf / rakam / + kısayolları")

// Gerçek tablet olayı -> NSEvent basıncı
let cg = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: P(100, 100), mouseButton: .left)!
cg.setIntegerValueField(.mouseEventSubtype, value: 1)
cg.setDoubleValueField(.mouseEventPressure, value: 0.3)
cg.setDoubleValueField(.tabletEventPointPressure, value: 0.3)
let te = NSEvent(cgEvent: cg)!
check(te.subtype == .tabletPoint && abs(te.pressure - 0.3) < 0.02, "tablet olayı basınç taşıyor (\(te.pressure))")

// Tüm semboller var mı
check(Tool.allCases.allSatisfy { NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) != nil }, "araç simgeleri mevcut")

// Hız: 200 uzun çizgi varken küçük bölge çizimi
let heavy = Model(), hc = CanvasView(model: heavy, display: 0, frame: NSRect(x: 0, y: 0, width: 1000, height: 640))
for i in 0..<200 {
    hc.begin(.pen, at: P(0, CGFloat(i) * 3), pressure: 0.5)
    for j in 1...500 { hc.move(to: P(CGFloat(j) * 2, CGFloat(i) * 3 + 10 * sin(CGFloat(j) / 10)), pressure: 0.5) }
    hc.end()
}
let rep = render(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext, t0 = Date()
let small = CGRect(x: 500, y: 300, width: 30, height: 30); ctx.clip(to: small)
for _ in 0..<50 { for it in heavy.items { it.draw(ctx, dirty: small) } }
let ms = Date().timeIntervalSince(t0) * 1000 / 50
check(ms < 8, String(format: "100 bin noktayla kare süresi %.2f ms", ms))

// Görüntüler
m.tool = .pen; m.ink = 0; m.mode = .draw
let bar = ToolbarHost(rootView: ToolbarView(model: m, pick: { _ in }, toggleMouse: {}, settings: {}, close: {}))
bar.frame = NSRect(origin: .zero, size: bar.fittingSize); print("çubuk", bar.fittingSize)
let barWin = NSWindow(contentRect: bar.frame, styleMask: .borderless, backing: .buffered, defer: false); barWin.contentView = bar
RunLoop.main.run(until: Date().addingTimeInterval(0.3))
let barRep = bar.bitmapImageRepForCachingDisplay(in: bar.bounds)!; bar.cacheDisplay(in: bar.bounds, to: barRep)
let out = NSImage(size: NSSize(width: 1000, height: 640), flipped: false) { r in
    NSColor(white: 0.45, alpha: 1).setFill(); r.fill()
    render().draw(in: r)
    let k = min(1, 960 / bar.frame.width), bw = bar.frame.width * k
    barRep.draw(in: NSRect(x: (1000 - bw) / 2, y: 30, width: bw, height: bar.frame.height * k)); return true
}
try! NSBitmapImageRep(data: out.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
store.removePersistentDomain(forName: suite)
print(failures == 0 ? "HEPSİ GEÇTİ" : "\(failures) HATA"); exit(failures == 0 ? 0 : 1)
