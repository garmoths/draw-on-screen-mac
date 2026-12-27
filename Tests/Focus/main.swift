import AppKit
// Başka bir uygulama öne geçince klavye çizimde kalıyor mu? Argüman: yardımcı uygulamanın yolu.
let app = NSApplication.shared
let suite = "local.drawonscreen.test.\(ProcessInfo.processInfo.processIdentifier)"
let store = UserDefaults(suiteName: suite)!
Prefs.shared = Prefs(store: store)
let d = AppDelegate(); app.delegate = d; app.setActivationPolicy(.accessory)
var bad = 0
func check(_ ok: Bool, _ s: String) { print(ok ? "✓" : "✗ HATA:", s); if !ok { bad += 1 } }
func pump(_ t: Double = 0.15) { let end = Date().addingTimeInterval(t); while Date() < end { if let e = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.02), inMode: .default, dequeue: true) { app.sendEvent(e) } } }
func helper(_ args: [String]) -> Process { let p = Process(); p.executableURL = URL(fileURLWithPath: CommandLine.arguments[1]); p.arguments = args; try! p.run(); return p }
func front() -> String { NSWorkspace.shared.frontmostApplication?.localizedName ?? "?" }
app.finishLaunching(); pump(1)
let w = app.windows.compactMap { $0 as? OverlayPanel }.first!
print("tuş gönderme izni:", CGPreflightPostEventAccess())
d.setMode(.draw); pump(0.3); check(w.isKeyWindow, "çizim açık, klavye bizde")
var h = helper([]); pump(1.5)
check(w.isKeyWindow, "başka pencere öne geçince klavye hâlâ çizimde (öndeki: \(front()))")
d.setMode(.off); pump(0.5); d.setMode(.draw); pump(0.4)
check(w.isKeyWindow, "o pencere öndeyken açınca klavye bizde (öndeki: \(front()))")
h.terminate(); pump(0.5); d.setMode(.off)
h = helper(["full"]); pump(2.5)
d.setMode(.draw); pump(0.5)
check(w.isKeyWindow && w.isOnActiveSpace, "tam ekran pencerede açılınca klavye bizde, yüzey görünür (öndeki: \(front()))")
h.terminate(); pump(1.5)
check(w.isKeyWindow, "ekran alanı değişince klavye hâlâ çizimde")
store.removePersistentDomain(forName: suite)
d.setMode(.off); print(bad == 0 ? "HEPSİ GEÇTİ" : "\(bad) HATA"); exit(bad == 0 ? 0 : 1)
