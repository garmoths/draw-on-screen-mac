import AppKit

/// Bir ekranı kaplayan saydam çizim yüzeyi.
final class CanvasView: NSView {
    let model: Model
    let display: CGDirectDisplayID
    var onEscape: (() -> Void)?
    var onMouseMode: (() -> Void)?
    var onEditingChanged: (() -> Void)?
    var isEditing: Bool { editor != nil }

    static var penEraserActive = false   // kalemin arka silgi ucu yaklaştı mı

    private var live: Item?
    private var anchor = CGPoint.zero
    private var lastRaw = CGPoint.zero
    private var pressure: CGFloat = 0.5
    private var activeTool: Tool?
    private var smartPending: [Item]?    // akıllı silgi sürüklenirken kalan nesneler
    private var fading: [(item: Item, end: Date)] = []   // kaybolan kalemin çizgileri
    private var fadeTimer: Timer?
    private var editor: TextEditor?
    private var editing: Item?           // yeniden düzenlenen metin

    init(model: Model, display: CGDirectDisplayID, frame: NSRect) {
        self.model = model; self.display = display
        super.init(frame: frame)
        clipsToBounds = true
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .cursorUpdate, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Çizim

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(dirtyRect)
        for item in smartPending ?? model.items where item.display == display && item !== editing {
            item.draw(ctx, dirty: dirtyRect)
        }
        for (item, end) in fading where item.bounds.intersects(dirtyRect) {
            ctx.saveGState()
            ctx.setAlpha(min(1, max(0, end.timeIntervalSinceNow / 0.5)))
            ctx.beginTransparencyLayer(in: item.bounds.intersection(dirtyRect), auxiliaryInfo: nil)
            item.draw(ctx, dirty: dirtyRect)
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
        live?.draw(ctx, dirty: dirtyRect)
    }

    /// Çizgi 1,5 saniye durur, yarım saniyede solar. Geri alma geçmişine girmez.
    private func fade(_ item: Item) {
        fading.append((item, Date().addingTimeInterval(2)))
        guard fadeTimer == nil else { return }
        let timer = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            for (item, end) in fading where end.timeIntervalSinceNow < 0.55 { setNeedsDisplay(item.bounds) }
            fading.removeAll { $0.end.timeIntervalSinceNow <= 0 }
            if fading.isEmpty { timer.invalidate(); fadeTimer = nil }
        }
        fadeTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    // MARK: Fare ve kalem

    private func location(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }

    /// Tabletten basınç gelirse 0...1, fare ve trackpad için nil.
    private func tabletPressure(_ e: NSEvent) -> CGFloat? {
        if e.subtype == .tabletPoint { return CGFloat(e.pressure) }
        if e.subtype != .touch, e.pressure > 0, e.pressure < 1 { return CGFloat(e.pressure) }
        return nil
    }

    override func mouseDown(with e: NSEvent) {
        window?.makeKey()
        let p = location(e)
        let wasEditing = editor != nil
        commitText()
        let tool: Tool = CanvasView.penEraserActive ? .eraser : model.tool
        if tool == .text {
            if let old = model.topItem(at: p, display: display, radius: 0), old.tool == .text {
                beginText(at: old.points[0], existing: old)
            } else if !wasEditing {
                beginText(at: CGPoint(x: p.x, y: p.y - model.width(for: .text) * 0.6), existing: nil)
            }
            return
        }
        begin(tool, at: p, pressure: tabletPressure(e))
    }
    override func mouseDragged(with e: NSEvent) { move(to: location(e), pressure: tabletPressure(e), shift: e.modifierFlags.contains(.shift)) }
    override func mouseUp(with e: NSEvent) { end() }

    // Kalemin yan tuşu genelde sağ tıktır: basılı tutup sürükleyince akıllı silgi olur.
    override func rightMouseDown(with e: NSEvent) { commitText(); begin(.smartEraser, at: location(e), pressure: nil) }
    override func rightMouseDragged(with e: NSEvent) { mouseDragged(with: e) }
    override func rightMouseUp(with e: NSEvent) { end() }

    func begin(_ tool: Tool, at p: CGPoint, pressure tablet: CGFloat?) {
        end()
        activeTool = tool; anchor = p; lastRaw = p
        if tool == .smartEraser {
            smartPending = model.items
            smartErase(from: p, to: p)
            return
        }
        let item = Item(tool: tool, color: model.color, width: model.width(for: tool), display: display)
        live = item
        if !tool.isShape {
            pressure = tablet ?? 0.5
            item.add(p, width: penWidth(item, tablet))
            setNeedsDisplay(item.tailRect)
        }
    }

    private func penWidth(_ item: Item, _ tablet: CGFloat?) -> CGFloat {
        guard item.tool == .pen || item.tool == .laser, let tablet else { return item.width }
        pressure += (tablet - pressure) * 0.4
        return item.width * max(0.1, 1 + Prefs.shared.pressure * (1.1 * pressure - 0.7))
    }

    func move(to raw: CGPoint, pressure tablet: CGFloat?, shift: Bool = false) {
        guard let tool = activeTool else { return }
        if tool == .smartEraser { smartErase(from: lastRaw, to: raw); lastRaw = raw; return }
        lastRaw = raw
        guard let item = live else { return }
        if tool.isShape {
            let old = item.bounds
            item.setShape(from: anchor, to: constrained(raw, tool: tool, shift: shift))
            setNeedsDisplay(old.isNull ? item.bounds : old.union(item.bounds))
            return
        }
        // Hafif yumuşatma: el titremesini alır, gecikme hissettirmez.
        let last = item.points[item.points.count - 1]
        let follow = 1 - 0.7 * Prefs.shared.smoothing
        let p = CGPoint(x: last.x + (raw.x - last.x) * follow, y: last.y + (raw.y - last.y) * follow)
        guard dist(p, last) > 0.6 else { return }
        item.add(p, width: penWidth(item, tablet))
        setNeedsDisplay(item.tailRect)
    }

    func end() {
        defer { activeTool = nil; live = nil; smartPending = nil }
        if let left = smartPending {
            if left.count != model.items.count { model.replaceItems(left) }
            return
        }
        guard let item = live else { return }
        if item.tool.isShape {
            guard item.points.count == 2, dist(item.points[0], item.points[1]) > 3 else { needsDisplay = true; return }
        } else if dist(lastRaw, item.points[item.points.count - 1]) > 0.6 {
            item.add(lastRaw, width: item.widths[item.widths.count - 1])
        }
        if item.tool == .laser { fade(item) } else { model.add(item) }
    }

    private func constrained(_ p: CGPoint, tool: Tool, shift: Bool) -> CGPoint {
        let dx = p.x - anchor.x, dy = p.y - anchor.y
        switch tool {
        case .line, .arrow:
            guard shift else { return p }
            let step = CGFloat.pi / 4, angle = (atan2(dy, dx) / step).rounded() * step, len = hypot(dx, dy)
            return CGPoint(x: anchor.x + cos(angle) * len, y: anchor.y + sin(angle) * len)
        default:
            guard tool == .square || shift else { return p }
            let side = max(abs(dx), abs(dy))
            return CGPoint(x: anchor.x + (dx < 0 ? -side : side), y: anchor.y + (dy < 0 ? -side : side))
        }
    }

    private func smartErase(from a: CGPoint, to b: CGPoint) {
        guard var left = smartPending else { return }
        let steps = max(1, Int(dist(a, b) / 5))
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let p = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            if let hit = model.topItem(at: p, display: display, radius: 7, in: left) {
                left.removeAll { $0 === hit }
                setNeedsDisplay(hit.bounds)
            }
        }
        smartPending = left
    }

    // MARK: Metin

    func beginText(at p: CGPoint, existing: Item?) {
        let size = existing?.width ?? model.width(for: .text)
        let color = existing?.color ?? model.color
        let view = TextEditor(origin: p, size: size, color: color, text: existing?.text ?? "")
        view.onCommit = { [weak self] in self?.commitText() }
        editing = existing
        editor = view
        addSubview(view)
        window?.makeFirstResponder(view)
        needsDisplay = true
        onEditingChanged?()
    }

    func commitText() {
        guard let view = editor else { return }
        let old = editing
        editor = nil; editing = nil
        let string = view.string
        view.removeFromSuperview()
        window?.makeFirstResponder(self)
        let empty = string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if let old, old.text == string, old.color == view.ink, old.width == view.size {
            // değişiklik yok
        } else if !(empty && old == nil) {
            var items = model.items
            let index = old.flatMap { o in items.firstIndex { $0 === o } }
            if let index { items.remove(at: index) }
            if !empty {
                let item = Item(tool: .text, color: view.ink, width: view.size, display: display)
                item.setText(string, at: view.frame.origin)
                items.insert(item, at: index ?? items.count)
            }
            model.replaceItems(items)
        }
        needsDisplay = true
        onEditingChanged?()
    }

    /// Renk, boyut ya da araç değişince çağrılır.
    func settingsChanged() {
        if let editor {
            if model.tool == .text { editor.restyle(size: model.width(for: .text), color: model.color) } else { commitText() }
        }
        cursorKey = ""
        updateCursor()
    }

    // MARK: Klavye

    // ⌘ ve ⌃ içeren birleşimler buraya, diğerleri keyDown'a gelir.
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        if editor == nil, e.type == .keyDown, !e.modifierFlags.intersection([.control, .command]).isEmpty, perform(e) { return true }
        return super.performKeyEquivalent(with: e)
    }

    override func keyDown(with e: NSEvent) { _ = perform(e) }

    private func perform(_ e: NSEvent) -> Bool {
        guard let action = Prefs.shared.action(for: e) else { return false }
        return perform(action, isRepeat: e.isARepeat)
    }

    @discardableResult
    func perform(_ action: Action, isRepeat: Bool = false) -> Bool {
        switch action {
        case .undo: model.undo()
        case .redo: model.redo()
        case .sizeUp: model.size = min(model.size + 1, 3)
        case .sizeDown: model.size = max(model.size - 1, 0)
        case .tool(let tool): model.tool = tool
        case .ink(let i): model.ink = i
        case _ where isRepeat: break
        case .board: model.board = model.board.next
        case .close: onEscape?()
        case .mouseMode: onMouseMode?()
        case .clear: model.clear()
        case .toggle, .toggleMouse, .clearAll: return false
        }
        return true
    }

    // MARK: İmleç

    override func cursorUpdate(with event: NSEvent) { updateCursor() }
    override func mouseMoved(with event: NSEvent) { updateCursor() }
    override func mouseEntered(with event: NSEvent) { updateCursor() }

    private var cursor = NSCursor.crosshair
    private var cursorKey = ""

    private func updateCursor() {
        guard model.mode == .draw, let window, window.frame.contains(NSEvent.mouseLocation) else { return }
        let tool = CanvasView.penEraserActive ? .eraser : model.tool
        let key = "\(tool)-\(model.ink)-\(model.size)"
        if key != cursorKey { cursorKey = key; cursor = makeCursor(tool) }
        cursor.set()
    }

    private func makeCursor(_ tool: Tool) -> NSCursor {
        switch tool {
        case .text: return .iBeam
        case .line, .arrow, .rect, .square, .ellipse: return .crosshair
        case .eraser: return ring(model.width(for: .eraser), fill: NSColor.white.withAlphaComponent(0.15))
        case .smartEraser: return ring(16, fill: NSColor.systemPink.withAlphaComponent(0.5))
        case .pen, .laser: return ring(max(7, model.width(for: .pen)), fill: model.color)
        case .highlighter: return ring(model.width(for: .highlighter), fill: model.color.withAlphaComponent(0.4))
        }
    }

    private func ring(_ d: CGFloat, fill: NSColor) -> NSCursor {
        let side = d + 6
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            let path = NSBezierPath(ovalIn: NSRect(x: 3, y: 3, width: d, height: d))
            fill.setFill(); path.fill()
            NSColor.black.withAlphaComponent(0.55).setStroke(); path.lineWidth = 3; path.stroke()
            NSColor.white.setStroke(); path.lineWidth = 1.5; path.stroke()
            return true
        }
        return NSCursor(image: image, hotSpot: NSPoint(x: side / 2, y: side / 2))
    }
}

/// Ekranın üstünde doğrudan yazılan metin kutusu.
final class TextEditor: NSTextView {
    var onCommit: (() -> Void)?
    private(set) var ink: NSColor
    private(set) var size: CGFloat
    private let history = UndoManager()

    init(origin: CGPoint, size: CGFloat, color: NSColor, text: String) {
        ink = color; self.size = size
        let storage = NSTextStorage(), layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 1e5, height: 1e5))
        container.lineFragmentPadding = 0
        container.widthTracksTextView = false
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        super.init(frame: NSRect(origin: origin, size: NSSize(width: 40, height: size * 1.3)), textContainer: container)
        textContainerInset = .zero
        minSize = NSSize(width: 40, height: size * 1.2)
        maxSize = NSSize(width: 1e5, height: 1e5)
        isHorizontallyResizable = true
        isVerticallyResizable = true
        drawsBackground = false
        isRichText = false
        allowsUndo = true
        isContinuousSpellCheckingEnabled = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticTextReplacementEnabled = false
        string = text
        restyle(size: size, color: color)
        setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
    }
    required init?(coder: NSCoder) { fatalError() }

    override var undoManager: UndoManager? { history }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func restyle(size: CGFloat, color: NSColor) {
        self.size = size; ink = color
        font = Item.font(size); textColor = color; insertionPointColor = color
        typingAttributes = Item.attributes(size: size, color: color)
        sizeToFit()
    }

    override func performKeyEquivalent(with e: NSEvent) -> Bool { shortcut(e) || super.performKeyEquivalent(with: e) }

    private func shortcut(_ e: NSEvent) -> Bool {
        guard !e.modifierFlags.intersection([.control, .command]).isEmpty else { return false }
        let command = e.modifierFlags.contains(.command)
        switch e.charactersIgnoringModifiers?.lowercased() {
        case "z":
            if e.modifierFlags.contains(.shift) { if history.canRedo { history.redo() } }
            else if history.canUndo { history.undo() }
        case "v" where command: pasteAsPlainText(nil)
        case "c" where command: copy(nil)
        case "x" where command: cut(nil)
        case "a" where command: selectAll(nil)
        default: return false
        }
        return true
    }

    override func keyDown(with e: NSEvent) {
        if shortcut(e) { return }
        if !hasMarkedText() {
            if e.keyCode == 53 { onCommit?(); return }
            if e.keyCode == 36 || e.keyCode == 76 {
                if e.modifierFlags.contains(.shift) { insertNewline(nil) } else { onCommit?() }
                return
            }
        }
        super.keyDown(with: e)
    }
}

final class OverlayPanel: NSPanel {
    /// Görünmez ama tamamen boş değil: tıklamalar alttaki pencereye kaçmasın.
    static let clearBackground = NSColor.black.withAlphaComponent(0.005)
    let canvas: CanvasView

    init(screen: NSScreen, model: Model) {
        let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
        canvas = CanvasView(model: model, display: id, frame: NSRect(origin: .zero, size: screen.frame.size))
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = OverlayPanel.clearBackground
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        contentView = canvas
        setFrame(screen.frame, display: false)
    }
    override var canBecomeKey: Bool { !ignoresMouseEvents }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
