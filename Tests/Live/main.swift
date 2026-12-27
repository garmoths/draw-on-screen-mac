import AppKit
// Gerçek pencereyi kısa süre açar; olayları yalnızca bu sürecin kuyruğuna koyar.
let app = NSApplication.shared
let suite = "local.drawonscreen.test.\(ProcessInfo.processInfo.processIdentifier)"
let store = UserDefaults(suiteName: suite)!          // gerçek ayarlara dokunmaz
Prefs.shared = Prefs(store: store)
let d = AppDelegate(); app.delegate = d; app.setActivationPolicy(.accessory)
var bad = 0
func check(_ ok: Bool, _ s: String) { print(ok ? "✓" : "✗ HATA:", s); if !ok { bad += 1 } }
func pump(_ t: Double = 0.15) { RunLoop.main.run(until: Date().addingTimeInterval(t)); while let e = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.02), inMode: .default, dequeue: true) { app.sendEvent(e) } }
app.finishLaunching()
let start = Date()
while d.model.mode == .off, Date().timeIntervalSince(start) < 4 { pump(0.05) }
print(String(format: "açılış %.2f sn", Date().timeIntervalSince(start))); pump(0.3)
let w = app.windows.compactMap { $0 as? OverlayPanel }.first!
func mouse(_ t: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) {
    app.postEvent(NSEvent.mouseEvent(with: t, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
}
func key(_ s: String, _ code: UInt16, _ f: NSEvent.ModifierFlags = []) {
    app.postEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: f, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code)!, atStart: false)
}
check(d.model.mode == .draw && w.isVisible, "çift tıklayınca çizim modu açılıyor")
check(w.isKeyWindow, "klavye çizim penceresinde (uygulama öne geçmeden: aktif=\(app.isActive))")
mouse(.leftMouseDown, 300, 500); for i in 1...20 { mouse(.leftMouseDragged, 300 + CGFloat(i) * 10, 500) }; mouse(.leftMouseUp, 500, 500); pump()
check(d.model.items.count == 1, "fareyle çizgi")
key("z", 6, .control); pump(); check(d.model.items.isEmpty, "Ctrl+Z")
key("t", 17); pump(); check(d.model.tool == .text, "T tuşu")
mouse(.leftMouseDown, 400, 600); mouse(.leftMouseUp, 400, 600); pump()
for (s, c) in [("s", 1), ("e", 14), ("l", 37), ("1", 18)] as [(String, UInt16)] { key(s, c) }
pump(); check(d.model.tool == .text, "yazarken harfler araç değiştirmiyor")
key("\r", 36); pump(); check(d.model.items.last?.text == "sel1", "metin: \(d.model.items.last?.text ?? "yok")")
key(" ", 49); pump(); check(d.model.mode == .mouse && !w.isKeyWindow && w.isVisible, "Boşluk: fare modu, klavye geri veriliyor, çizim ekranda")
d.toggleMouse(); pump(); check(d.model.mode == .draw && w.isKeyWindow, "çizim moduna dönüş")
key("\u{1b}", 53); pump(); check(d.model.mode == .off && !w.isVisible, "Esc kapatıyor")
d.handle(URL(string: "drawonscreen://renk/mavi")!); d.handle(URL(string: "drawonscreen://kalinlik/4")!); d.handle(URL(string: "drawonscreen://arac/akilli-silgi")!)
check(d.model.ink == 3 && d.model.size == 3 && d.model.tool == .smartEraser, "URL ile renk, kalınlık, araç")
d.setMode(.off); app.deactivate(); pump(0.8)
let wasActive = app.isActive
d.model.tool = .pen; d.toggle(); pump(0.4)
check(!wasActive && w.isKeyWindow, "başka uygulama öndeyken açılınca klavye çizimde (önce aktif=\(wasActive), sonra aktif=\(app.isActive))")
key("e", 14); pump(); check(d.model.tool == .eraser, "o durumda E tuşu silgiye geçiyor")
// Ayarlar penceresi: kısayolu gerçek pencerede değiştir
d.setMode(.draw); pump(); mouse(.leftMouseDown, 300, 500); mouse(.leftMouseDragged, 400, 520); mouse(.leftMouseUp, 400, 520); pump()
let drawn = d.model.items.count
Prefs.shared.clearOnClose = true
d.handle(URL(string: "drawonscreen://ayarlar")!); pump(0.5)
let sw = app.windows.compactMap { $0 as? SettingsWindow }.first!
check(sw.isVisible && !w.isVisible, "ayarlar açılıyor, çizim yüzeyi çekiliyor")
check(drawn > 0 && d.model.items.count == drawn, "ayarları açmak çizimleri silmiyor")
func setKey(_ s: String, _ code: UInt16, _ f: NSEvent.ModifierFlags = []) {
    app.postEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: f, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sw.windowNumber, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code)!, atStart: false)
}
sw.recorder.toggle(.tool(.pen)); setKey("b", 11); pump()
check(Prefs.shared.shortcut(.tool(.pen)).label == "B" && sw.recorder.target == nil, "kalem tuşu B oldu")
sw.recorder.toggle(.toggle); setKey("g", 5, [.control, .option, .command]); pump()
check(Prefs.shared.shortcut(.toggle).label == "⌃⌥⌘G" && Prefs.shared.rejected.isEmpty, "genel kısayol değişti ve macOS kabul etti")
check(app.windows.isEmpty == false && NSApp.mainMenu != nil, "menü duruyor")
sw.performClose(nil); pump(); check(!sw.isVisible, "ayarlar kapanıyor")
d.setMode(.draw); pump(); d.model.tool = .line
key("p", 35); pump(); check(d.model.tool == .line, "eski tuş P artık çalışmıyor")
key("b", 11); pump(); check(d.model.tool == .pen, "yeni tuş B kalemi seçiyor")
key("\u{1b}", 53); pump(); check(d.model.items.isEmpty, "\"kapatınca temizle\" çalışıyor")

// Tahta ve kaybolan kalem
d.setMode(.draw); pump()
key("b", 11); pump()
check(d.model.board == .none && d.model.tool == .pen, "B kaleme atanmışken tahtayı açmıyor")
Prefs.shared.resetShortcuts()
key("b", 11); pump(); check(d.model.board == .white && w.backgroundColor == .white, "B beyaz tahta açıyor")
d.setMode(.mouse); pump(); check(w.backgroundColor.alphaComponent < 0.01, "fare modunda tahta alttaki uygulamayı kapatmıyor")
d.setMode(.draw); d.setMode(.off); check(d.model.board == .none, "kapatınca tahta sıfırlanıyor")

// ⌘'li çizim kısayolları yalnızca çizerken sistem genelinde
Prefs.shared.assign(Shortcut("2", 19, .command), to: .ink(1))
check(d.drawingActions.isEmpty, "kapalıyken ⌘ kısayolları diğer uygulamalara kalıyor")
d.setMode(.draw); pump()
check(d.drawingActions.contains(.ink(1)) && d.drawingActions.contains(.undo), "çizerken ⌘2 ve geri al kayıtlı")
d.model.ink = 0; d.drawingHotKey(d.drawingActions.firstIndex(of: .ink(1))!); check(d.model.ink == 1, "kayıtlı kısayol rengi değiştiriyor")
w.canvas.beginText(at: NSPoint(x: 200, y: 200), existing: nil); check(d.drawingActions.isEmpty, "metin yazarken ⌘Z metin kutusuna kalıyor")
w.canvas.commitText(); check(!d.drawingActions.isEmpty, "metin bitince kısayollar geri geliyor")
d.setMode(.mouse); check(d.drawingActions.isEmpty, "fare modunda ⌘ kısayolları alttaki uygulamaya gidiyor")
d.setMode(.off)

// Araç çubuğunu sürükleme
let bar = app.windows.compactMap { $0 as? ToolbarPanel }.first!
var cursor = NSPoint.zero
bar.pointer = { cursor }
func barMouse(_ t: NSEvent.EventType, _ p: NSPoint) {
    cursor = p
    app.postEvent(NSEvent.mouseEvent(with: t, location: bar.convertPoint(fromScreen: p), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: bar.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
    pump(0.02)
}
func dragBar(fromX x: CGFloat, by dx: CGFloat, _ dy: CGFloat) {
    let s = NSPoint(x: bar.frame.minX + x, y: bar.frame.midY)
    barMouse(.leftMouseDown, s)
    for i in 1...8 { barMouse(.leftMouseDragged, NSPoint(x: s.x + dx * CGFloat(i) / 8, y: s.y + dy * CGFloat(i) / 8)) }
    barMouse(.leftMouseUp, NSPoint(x: s.x + dx, y: s.y + dy)); pump()
}
let lineX: CGFloat = 210   // çizgi düğmesi
for mode in [Model.Mode.draw, .mouse] {
    let name = mode == .draw ? "çizim modu" : "fare modu"
    d.setMode(mode); pump(0.3); d.model.tool = .pen
    for (x, part) in [(CGFloat(17), "tutamaç"), (lineX, "düğme")] {
        let from = bar.frame.origin
        dragBar(fromX: x, by: -60, 90)
        check(bar.frame.origin == NSPoint(x: from.x - 60, y: from.y + 90), "\(name): çubuk \(part) üzerinden taşınıyor")
    }
    check(d.model.tool == .pen && d.model.mode == mode, "\(name): taşırken düğmeye basılmış sayılmıyor")
    let p = NSPoint(x: bar.frame.minX + lineX, y: bar.frame.midY)
    barMouse(.leftMouseDown, p); barMouse(.leftMouseUp, p); pump()
    check(d.model.tool == .line, "\(name): normal tıklama hâlâ çalışıyor")
}
let kept = bar.frame.origin
d.setMode(.off); pump(); d.setMode(.draw); pump()
check(bar.frame.origin == kept, "kapatıp açınca yerinde kalıyor")
check(Prefs(store: store).toolbarOffset != nil, "yeri kaydediliyor")
dragBar(fromX: 17, by: -9000, 9000)
check(NSScreen.screens.contains { $0.frame.contains(bar.frame) }, "ekranın dışına çıkmıyor")
store.removePersistentDomain(forName: suite)
d.setMode(.off); print(bad == 0 ? "HEPSİ GEÇTİ" : "\(bad) HATA"); exit(bad == 0 ? 0 : 1)
