import AppKit
import SwiftUI

struct ToolbarView: View {
    @ObservedObject var model: Model
    @ObservedObject var prefs = Prefs.shared
    let pick: (Tool) -> Void
    let toggleMouse: () -> Void
    let settings: () -> Void
    let close: () -> Void

    /// "Kalem (P)" gibi, güncel kısayollarla birlikte.
    private func help(_ title: String, _ actions: Action...) -> String {
        let keys = actions.map { prefs.shortcut($0).label }.filter { !$0.isEmpty }
        return keys.isEmpty ? title : "\(title) (\(keys.joined(separator: " / ")))"
    }

    var body: some View {
        HStack(spacing: 4) {
            Grip()
            IconButton(symbol: "cursorarrow", help: help("Fare modu", .mouseMode, .toggleMouse) + " – çizimler kalır, altındaki uygulamayı kullanırsın",
                       selected: model.mode == .mouse, action: toggleMouse)
            separator
            ForEach(Tool.allCases, id: \.self) { tool in
                IconButton(symbol: tool.symbol, help: help(tool.title, .tool(tool)) + tool.hint,
                           selected: model.mode == .draw && model.tool == tool,
                           badge: tool == .smartEraser) { pick(tool) }
            }
            separator
            ForEach(0..<6, id: \.self) { i in
                Button { model.ink = i } label: {
                    ZStack {
                        Circle().fill(Color(nsColor: prefs.nsColor(i))).frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))
                        if model.ink == i { Circle().strokeBorder(.white, lineWidth: 2).frame(width: 26, height: 26) }
                    }
                    .frame(width: 28, height: 34).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(help(prefs.colorName(i), .ink(i)))
                .accessibilityLabel(prefs.colorName(i))
            }
            separator
            ForEach(0..<4, id: \.self) { i in
                Button { model.size = i } label: {
                    Circle().fill(.white.opacity(model.size == i ? 1 : 0.45))
                        .frame(width: CGFloat(5 + i * 4), height: CGFloat(5 + i * 4))
                        .frame(width: 26, height: 34)
                        .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(model.size == i ? 0.18 : 0)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(help("Kalınlık \(i + 1)", .sizeDown, .sizeUp))
                .accessibilityLabel("Kalınlık \(i + 1)")
            }
            separator
            IconButton(symbol: "rectangle.inset.filled", help: help("Beyaz / siyah tahta", .board), selected: model.board != .none) { model.board = model.board.next }
            IconButton(symbol: "arrow.uturn.backward", help: help("Geri al", .undo), enabled: !model.undoStack.isEmpty) { model.undo() }
            IconButton(symbol: "arrow.uturn.forward", help: help("Yinele", .redo), enabled: !model.redoStack.isEmpty) { model.redo() }
            IconButton(symbol: "trash", help: help("Hepsini temizle", .clear, .clearAll), enabled: !model.items.isEmpty) { model.clear() }
            separator
            IconButton(symbol: "gearshape", help: "Ayarlar", action: settings)
            IconButton(symbol: "xmark", help: help("Kapat", .close, .toggle), action: close)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(white: 0.11).opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
        .environment(\.colorScheme, .dark)
        .fixedSize()
    }

    private var separator: some View {
        Rectangle().fill(.white.opacity(0.16)).frame(width: 1, height: 22).padding(.horizontal, 4)
    }
}

/// Çubuğun tutulup taşınabildiğini gösterir; aslında her yerinden sürüklenir.
private struct Grip: View {
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<2, id: \.self) { _ in
                VStack(spacing: 3) { ForEach(0..<4, id: \.self) { _ in Circle().frame(width: 3, height: 3) } }
            }
        }
        .foregroundStyle(.white.opacity(0.4))
        .frame(width: 14, height: 34)
        .contentShape(Rectangle())
        .help("Sürükleyip taşı")
        .accessibilityLabel("Çubuğu taşı")
    }
}

private struct IconButton: View {
    let symbol: String
    let help: String
    var selected = false
    var enabled = true
    var badge = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white.opacity(enabled ? 1 : 0.3))
                .overlay(alignment: .topTrailing) {
                    if badge { Image(systemName: "sparkle").font(.system(size: 8, weight: .bold)).foregroundStyle(.yellow).offset(x: 5, y: -5) }
                }
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? Color(red: 0.04, green: 0.46, blue: 0.95) : .white.opacity(hover && enabled ? 0.12 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { hover = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

final class ToolbarHost: NSHostingView<ToolbarView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func cursorUpdate(with event: NSEvent) { NSCursor.arrow.set() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if !trackingAreas.contains(where: { $0.owner === self && $0.options.contains(.cursorUpdate) && $0.options.contains(.activeAlways) }) {
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.cursorUpdate, .activeAlways, .inVisibleRect], owner: self))
        }
    }
}

final class ToolbarPanel: NSPanel {
    /// Testlerde sahte imleç vermek için değiştirilebilir.
    var pointer: () -> NSPoint = { NSEvent.mouseLocation }
    private var grab: (mouse: NSPoint, origin: NSPoint)?
    private var dragging = false

    init(view: ToolbarView) {
        let host = ToolbarHost(rootView: view)
        super.init(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = false   // taşımayı sendEvent yapıyor
        allowsToolTipsWhenApplicationIsInactive = true
        contentView = host
    }
    override var canBecomeKey: Bool { false }

    /// Düğmelerin üstünden başlasa bile sürükleme çubuğu taşır; kıpırdamayan tıklama düğmeye gider.
    override func sendEvent(_ e: NSEvent) {
        switch e.type {
        case .leftMouseDown:
            grab = (pointer(), frame.origin)
            dragging = false
        case .leftMouseDragged:
            guard let grab else { break }
            let p = pointer(), dx = p.x - grab.mouse.x, dy = p.y - grab.mouse.y
            if !dragging, hypot(dx, dy) < 5 { break }
            dragging = true
            let screen = NSScreen.screens.first { $0.frame.contains(p) } ?? self.screen
            setFrameOrigin(clamped(NSPoint(x: grab.origin.x + dx, y: grab.origin.y + dy), to: screen))
            super.sendEvent(outside(e))
            return
        case .leftMouseUp:
            let moved = dragging
            grab = nil; dragging = false
            if moved {
                super.sendEvent(outside(e))   // altındaki düğme basılmış sayılmasın
                if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: frame.midX, y: frame.midY)) }) {
                    Prefs.shared.toolbarOffset = CGPoint(x: frame.minX - screen.frame.minX, y: frame.minY - screen.frame.minY)
                }
                return
            }
        default: break
        }
        super.sendEvent(e)
    }

    private func outside(_ e: NSEvent) -> NSEvent {
        NSEvent.mouseEvent(with: e.type, location: NSPoint(x: -5000, y: -5000), modifierFlags: e.modifierFlags, timestamp: e.timestamp,
                           windowNumber: windowNumber, context: nil, eventNumber: e.eventNumber, clickCount: 1, pressure: e.pressure) ?? e
    }

    /// Çubuk hiçbir zaman ekranın dışında kalmaz.
    private func clamped(_ p: NSPoint, to screen: NSScreen?) -> NSPoint {
        guard let area = screen?.frame else { return p }
        return NSPoint(x: max(area.minX, min(p.x, area.maxX - frame.width)), y: max(area.minY, min(p.y, area.maxY - frame.height)))
    }

    func place(on screen: NSScreen) {
        if isVisible, screen.frame.intersects(frame) { return }
        if let offset = Prefs.shared.toolbarOffset {
            setFrameOrigin(clamped(NSPoint(x: screen.frame.minX + offset.x, y: screen.frame.minY + offset.y), to: screen))
        } else {
            let area = screen.visibleFrame
            setFrameOrigin(NSPoint(x: area.midX - frame.width / 2, y: area.minY + 24))
        }
    }
}
