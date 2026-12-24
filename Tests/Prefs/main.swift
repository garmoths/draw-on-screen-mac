import AppKit
import SwiftUI
let app = NSApplication.shared; app.setActivationPolicy(.prohibited)
var bad = 0
func check(_ ok: Bool, _ s: String) { print(ok ? "✓" : "✗ HATA:", s); if !ok { bad += 1 } }
let suite = "local.drawonscreen.test.\(ProcessInfo.processInfo.processIdentifier)"
let store = UserDefaults(suiteName: suite)!
func key(_ s: String, _ code: UInt16, _ f: NSEvent.ModifierFlags = []) -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: f, timestamp: 0, windowNumber: 0, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code)!
}
let p = Prefs(store: store); Prefs.shared = p

check(Set(Action.all.map(\.id)).count == Action.all.count, "her işin ayrı kimliği var")
var clash: [String] = []
for (i, a) in Action.all.enumerated() { for b in Action.all[(i + 1)...] where a.standard.matches(b.standard) { clash.append("\(a.id)=\(b.id)") } }
check(clash.isEmpty, "varsayılanlar çakışmıyor \(clash)")
check(p.action(for: key("z", 6, .command)) == .undo && p.action(for: key("Z", 6, [.command, .shift])) == .redo, "⌘Z / ⇧⌘Z yedekleri")
check(p.action(for: key("+", 21, .shift)) == .sizeUp, "Türkçe klavyede Shift ile yazılan + çalışıyor")
check(p.action(for: key("P", 35, .shift)) == nil, "Shift+P, P ile karışmıyor")
check(p.assign(Shortcut("m", 46), to: .toggle) == .needsModifier && p.shortcut(.toggle).label == "⌃⌥D", "genel kısayol tek harf olamıyor")
check(p.assign(Shortcut(special: 96), to: .toggle) == .ok && p.shortcut(.toggle).label == "F5", "F5 genel kısayol olabiliyor")
check(p.assign(Shortcut("e", 14), to: .tool(.pen)) == .taken(from: .tool(.eraser)) && p.shortcut(.tool(.eraser)).isEmpty, "çakışan tuş eskisinden alınıyor")
check(p.action(for: key("e", 14)) == .tool(.pen), "E artık kalem")
let shifted = Shortcut(event: key("!", 18, [.control, .shift]))!
check(shifted.carbonModifiers == Shortcut("x", 0, [.control, .shift]).carbonModifiers, "Shift'li rakamda Shift korunuyor")
p.setColor(NSColor(srgbRed: 0.5, green: 0, blue: 1, alpha: 1), at: 1)
p.setSize(999, .pen, 3); p.setSize(7, .pen, 0); p.pressure = 0; p.smoothing = 0; p.clearOnClose = true
check(p.size(.pen, 3) == 60, "boyut sınırda tutuluyor")

let q = Prefs(store: store)
check(q.shortcut(.toggle).label == "F5" && q.shortcut(.tool(.eraser)).isEmpty && q.shortcut(.tool(.pen)).label == "E", "kısayollar yeniden açılınca duruyor")
check(q.colors[1] == "8000FF" && q.size(.pen, 0) == 7 && q.pressure == 0 && q.clearOnClose, "renk, boyut ve seçenekler duruyor")

let m = Model(), c = CanvasView(model: m, display: 0, frame: NSRect(x: 0, y: 0, width: 400, height: 300))
m.size = 0; c.begin(.pen, at: .zero, pressure: 0.1); c.move(to: CGPoint(x: 50, y: 0), pressure: 1); c.end()
check(m.items[0].widths.allSatisfy { abs($0 - 7) < 0.001 }, "basınç kapalıyken kalınlık sabit")
check(m.items[0].points[1].x == 50, "yumuşatma kapalıyken çizgi kalemi birebir izliyor")

store.set([1.0, 2.0], forKey: "sizes.pen"); store.set(["zz"], forKey: "colors"); store.set(Data([1, 2]), forKey: "shortcuts")
let broken = Prefs(store: store)
check(broken.size(.pen, 0) == 2.5 && broken.colors == Prefs.standardColors && broken.shortcut(.toggle).label == "⌃⌥D", "bozuk kayıtta varsayılana dönüyor")
p.resetShortcuts(); p.resetLook()
check(Action.all.allSatisfy { p.shortcut($0) == $0.standard } && p.size(.pen, 0) == 2.5, "sıfırlama")

p.pressure = 1; p.smoothing = 0.5; p.clearOnClose = false
let r = Recorder(), pages = SettingsView.Page.allCases
let sheet = NSImage(size: NSSize(width: 1060, height: 1220))
var reps: [NSBitmapImageRep] = []
for page in pages {
    let host = NSHostingView(rootView: SettingsView(recorder: r, page: page)); host.frame = NSRect(x: 0, y: 0, width: 520, height: 600)
    let win = NSWindow(contentRect: host.frame, styleMask: .titled, backing: .buffered, defer: false); win.isReleasedWhenClosed = false; win.contentView = host
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!; host.cacheDisplay(in: host.bounds, to: rep); reps.append(rep)
}
sheet.lockFocus(); NSColor.gray.setFill(); NSRect(x: 0, y: 0, width: 1060, height: 1220).fill()
for (i, rep) in reps.enumerated() { rep.draw(in: NSRect(x: 10 + (i % 2) * 530, y: 610 - (i / 2) * 610, width: 520, height: 600)) }
sheet.unlockFocus()
try! NSBitmapImageRep(data: sheet.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
store.removePersistentDomain(forName: suite)
print(bad == 0 ? "HEPSİ GEÇTİ" : "\(bad) HATA"); exit(bad == 0 ? 0 : 1)
