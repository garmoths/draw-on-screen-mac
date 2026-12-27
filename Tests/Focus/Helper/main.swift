import AppKit
// Test için sıradan bir uygulama: öne geçer, istenirse tam ekran olur, aldığı tuşları yazar.
let app = NSApplication.shared; app.setActivationPolicy(.regular)
let w = NSWindow(contentRect: NSRect(x: 300, y: 300, width: 500, height: 300), styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false)
w.title = "Deneme penceresi"; w.collectionBehavior = .fullScreenPrimary
w.makeKeyAndOrderFront(nil)
DispatchQueue.main.async { app.activate(ignoringOtherApps: true); if CommandLine.arguments.contains("full") { w.toggleFullScreen(nil) } }
NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in print("YARDIMCI TUŞ ALDI", e.keyCode); fflush(stdout); return nil }
DispatchQueue.main.asyncAfter(deadline: .now() + 12) { exit(0) }
app.run()
