import AppKit
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    private var overlays: [OverlayPanel] = []
    private var toolbar: ToolbarPanel!
    private var statusItem: NSStatusItem!
    private var hotKeys: [EventHotKeyRef] = []
    private(set) var drawingActions: [Action] = []
    private var settingsWindow: SettingsWindow?
    private var menuItems: [(NSMenuItem, Action)] = []
    private var previousApp: NSRunningApplication?
    private var openedByURL = false

    func applicationWillFinishLaunching(_ note: Notification) {
        NSEvent.isMouseCoalescingEnabled = false
        toolbar = ToolbarPanel(view: ToolbarView(
            model: model,
            pick: { [unowned self] tool in model.tool = tool; setMode(.draw) },
            toggleMouse: { [unowned self] in toggleMouse() },
            settings: { [unowned self] in showSettings() },
            close: { [unowned self] in setMode(.off) }))
        model.settingsChanged = { [unowned self] in overlays.forEach { $0.canvas.settingsChanged() } }
        model.itemsChanged = { [unowned self] in overlays.forEach { $0.canvas.needsDisplay = true } }
        Prefs.shared.changed = { [unowned self] in overlays.forEach { $0.canvas.settingsChanged() }; updateMenuKeys() }
        Prefs.shared.hotKeysChanged = { [unowned self] in registerHotKeys() }
        model.boardChanged = { [unowned self] in updateBoard() }
        buildOverlays()
        setUpStatusItem()
        installHotKeyHandler()
        registerHotKeys()

        NSEvent.addLocalMonitorForEvents(matching: .tabletProximity) { AppDelegate.proximity($0); return $0 }
        NSEvent.addGlobalMonitorForEvents(matching: .tabletProximity) { AppDelegate.proximity($0) }

        if let front = NSWorkspace.shared.frontmostApplication, front != .current { previousApp = front }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app != .current {
                self?.previousApp = app
                // Şifre penceresi gibi sistem panellerine karışma; sıradan uygulamalardan klavyeyi geri al.
                if app.activationPolicy == .regular { self?.reclaimKeyboardSoon() }
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.reclaimKeyboardSoon()
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            buildOverlays()
            let mode = model.mode
            if mode != .off { setMode(mode) }
        }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        // URL ile açıldıysa kararı URL verir; çift tıklandıysa doğrudan çizime başla.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [self] in
            if !openedByURL, model.mode == .off { setMode(.draw) }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        setMode(.draw); return false
    }

    private static func proximity(_ e: NSEvent) {
        CanvasView.penEraserActive = e.isEnteringProximity && e.pointingDeviceType == .eraser
    }

    // MARK: Modlar

    private func buildOverlays() {
        overlays.forEach { $0.canvas.commitText(); $0.canvas.end(); $0.orderOut(nil) }
        overlays = NSScreen.screens.map { screen in
            let panel = OverlayPanel(screen: screen, model: model)
            panel.canvas.onEscape = { [unowned self] in setMode(.off) }
            panel.canvas.onMouseMode = { [unowned self] in toggleMouse() }
            panel.canvas.onEditingChanged = { [unowned self] in registerHotKeys() }
            return panel
        }
        updateBoard()
    }

    /// Tahta yalnızca çizerken görünür; fare modunda alttaki uygulamayı kapatmasın.
    private func updateBoard() {
        let color: NSColor
        switch model.mode == .draw ? model.board : .none {
        case .none: color = OverlayPanel.clearBackground
        case .white: color = .white
        case .black: color = NSColor(srgbRed: 0.09, green: 0.10, blue: 0.12, alpha: 1)
        }
        overlays.forEach { $0.backgroundColor = color }
    }

    /// Çizim açıkken başka uygulama öne geçerse klavye ona kayar ve kısayollar çalışmaz görünür.
    /// Yüzey zaten bütün ekranı kapladığı için klavyeyi geri alıyoruz.
    private func reclaimKeyboardSoon() {
        for delay in [0.05, 0.35] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.reclaimKeyboard() }
        }
    }

    private func reclaimKeyboard() {
        guard model.mode == .draw, !overlays.contains(where: { $0.isKeyWindow }) else { return }
        let target = overlays.first { $0.canvas.isEditing } ?? overlays.first { $0.frame.contains(NSEvent.mouseLocation) } ?? overlays.first
        target?.makeKeyAndOrderFront(nil)
        toolbar.orderFrontRegardless()
    }

    func setMode(_ mode: Model.Mode, keepDrawings: Bool = false) {
        overlays.forEach { $0.canvas.commitText(); $0.canvas.end() }
        model.mode = mode
        registerHotKeys()
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        switch mode {
        case .draw:
            overlays.forEach { $0.ignoresMouseEvents = false; $0.orderFrontRegardless() }
            let target = overlays.first { $0.frame == screen?.frame } ?? overlays.first
            target?.makeKeyAndOrderFront(nil)
            target?.makeFirstResponder(target?.canvas)
        case .mouse:
            // Klavye odağını alttaki uygulamaya geri vermek için pencereyi kapatıp odaksız açıyoruz.
            overlays.forEach { $0.orderOut(nil); $0.ignoresMouseEvents = true; $0.orderFrontRegardless() }
            returnFocus()
            NSCursor.arrow.set()
        case .off:
            overlays.forEach { $0.orderOut(nil) }
            toolbar.orderOut(nil)
            model.board = .none
            if Prefs.shared.clearOnClose, !keepDrawings { model.clear() }
            returnFocus()
            NSCursor.arrow.set()
            return
        }
        if let screen { toolbar.place(on: screen) }
        toolbar.orderFrontRegardless()
    }

    private func returnFocus() {
        guard NSApp.isActive, settingsWindow?.isVisible != true, let previousApp, !previousApp.isTerminated else { return }
        if #available(macOS 14, *) {
            NSApp.yieldActivation(to: previousApp)
            previousApp.activate(from: .current, options: [])
        } else {
            previousApp.activate(options: .activateIgnoringOtherApps)
        }
    }

    @objc func toggle() { setMode(model.mode == .off ? .draw : .off) }
    @objc func toggleMouse() { setMode(model.mode == .draw ? .mouse : .draw) }
    @objc func clear() { overlays.forEach { $0.canvas.commitText() }; model.clear() }

    // MARK: URL komutları  (drawonscreen://toggle)

    func application(_ application: NSApplication, open urls: [URL]) {
        openedByURL = true
        urls.forEach(handle)
    }

    func handle(_ url: URL) {
        let argument = url.pathComponents.last { $0 != "/" }?.lowercased() ?? ""
        switch url.host?.lowercased() {
        case "toggle": toggle()
        case "ac", "on": setMode(.draw)
        case "kapat", "off": setMode(.off)
        case "fare": toggleMouse()
        case "temizle": clear()
        case "geri": model.undo()
        case "ileri": model.redo()
        case "ayarlar": showSettings()
        case "tahta": setMode(.draw); model.board = model.board.next
        case "arac":
            if let tool = Tool.names[argument] { model.tool = tool; setMode(.draw) }
        case "renk":
            if let i = inkSlugs.firstIndex(of: argument) ?? Int(argument).map({ $0 - 1 }), (0..<6).contains(i) { model.ink = i }
        case "kalinlik":
            if let n = Int(argument), (1...4).contains(n) { model.size = n - 1 }
        default: NSLog("DrawOnScreen: bilinmeyen komut %@", url.absoluteString)
        }
    }

    // MARK: Genel kısayollar (izin gerektirmez)

    private func installHotKeyHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            let app = Unmanaged<AppDelegate>.fromOpaque(context!).takeUnretainedValue()
            switch id.id {
            case 1: app.toggle()
            case 2: app.toggleMouse()
            case 3: app.clear()
            default: app.drawingHotKey(Int(id.id) - 100)
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)

    }

    private func unregisterHotKeys() {
        hotKeys.forEach { UnregisterEventHotKey($0) }
        hotKeys = []
    }

    func registerHotKeys() {
        unregisterHotKeys()
        var rejected: Set<Action> = []
        for (i, action) in Action.global.enumerated() {
            let shortcut = Prefs.shared.shortcut(action)
            if shortcut.isEmpty { continue }
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(shortcut.code), shortcut.carbonModifiers,
                                             EventHotKeyID(signature: 0x454B4C4D, id: UInt32(i + 1)),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { hotKeys.append(ref) } else { rejected.insert(action) }
        }
        if Prefs.shared.rejected != rejected { Prefs.shared.rejected = rejected }

        // Metin yazılırken ⌘Z, ⌘C gibi tuşlar metin kutusuna kalsın.
        drawingActions = []
        guard model.mode == .draw, !overlays.contains(where: { $0.canvas.isEditing }) else { return }
        for (shortcut, action) in Prefs.shared.modifiedDrawingShortcuts {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(shortcut.code), shortcut.carbonModifiers,
                                             EventHotKeyID(signature: 0x454B4C4D, id: UInt32(100 + drawingActions.count)),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { hotKeys.append(ref); drawingActions.append(action) }
        }
    }

    func drawingHotKey(_ index: Int) {
        guard model.mode == .draw, drawingActions.indices.contains(index) else { return }
        let action = drawingActions[index]
        (overlays.first { $0.isKeyWindow } ?? overlays.first)?.canvas.perform(action)
        reclaimKeyboard()
    }

    // MARK: Ayarlar

    @objc func showSettings() {
        setMode(.off, keepDrawings: true)
        if settingsWindow == nil {
            let window = SettingsWindow()
            window.recorder.listening = { [unowned self] on in on ? unregisterHotKeys() : registerHotKeys() }
            window.closed = { [unowned self] in DispatchQueue.main.async { [self] in returnFocus() } }
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: Menü çubuğu

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "pencil.tip.crop.circle", accessibilityDescription: "DrawOnScreen")
        let menu = NSMenu()
        func add(_ title: String, _ selector: Selector, _ action: Action? = nil) {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
            if let action { menuItems.append((item, action)) }
        }
        add("Aç / Kapat", #selector(toggle), .toggle)
        add("Fare / Çizim modu", #selector(toggleMouse), .toggleMouse)
        add("Hepsini temizle", #selector(clear), .clearAll)
        menu.addItem(.separator())
        add("Ayarlar…", #selector(showSettings))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "DrawOnScreen'den çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        statusItem.menu = menu
        updateMenuKeys()

        // Ayarlar penceresi ⌘W ile kapansın.
        let main = NSMenu(), holder = NSMenuItem(), window = NSMenu(title: "Pencere")
        window.addItem(NSMenuItem(title: "Kapat", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        holder.submenu = window
        main.addItem(NSMenuItem()); main.addItem(holder)
        NSApp.mainMenu = main
    }

    private func updateMenuKeys() {
        for (item, action) in menuItems {
            let shortcut = Prefs.shared.shortcut(action)
            item.keyEquivalent = shortcut.isSpecial ? "" : shortcut.key
            item.keyEquivalentModifierMask = shortcut.flags
        }
    }
}
