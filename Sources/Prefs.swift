import AppKit
import Carbon.HIToolbox

/// Kaydedilmiş bir tuş birleşimi. `key` boşsa kısayol atanmamış demektir.
struct Shortcut: Codable, Equatable {
    var key: String      // yazılan karakter ya da özel tuşlar için "#kod"
    var code: UInt16     // genel kısayollar için fiziksel tuş
    var mods: UInt

    static let none = Shortcut(key: "", code: 0, mods: 0)
    static let modifierMask: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    static let special: [Int: String] = [
        kVK_Escape: "Esc", kVK_Space: "Boşluk", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Return: "↩",
        kVK_ANSI_KeypadEnter: "⌅", kVK_Tab: "⇥", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑",
        kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7",
        kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13",
        kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    init(key: String, code: UInt16, mods: UInt) { self.key = key; self.code = code; self.mods = mods }
    init(_ key: String, _ code: Int, _ flags: NSEvent.ModifierFlags = []) {
        self.init(key: key, code: UInt16(code), mods: flags.rawValue)
    }
    init(special code: Int) { self.init("#\(code)", code) }

    init?(event e: NSEvent) {
        let flags = e.modifierFlags.intersection(Shortcut.modifierMask)
        if Shortcut.special[Int(e.keyCode)] != nil {
            self.init("#\(e.keyCode)", Int(e.keyCode), flags)
            return
        }
        guard let char = e.charactersIgnoringModifiers?.lowercased(), !char.isEmpty else { return nil }
        self.init(char, Int(e.keyCode), flags)
    }

    var isEmpty: Bool { key.isEmpty }
    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: mods) }
    var isSpecial: Bool { key.hasPrefix("#") && key.count > 1 }
    var isFunctionKey: Bool { isSpecial && (Shortcut.special[Int(code)] ?? "").hasPrefix("F") }
    /// "+" gibi işaretlerde Shift zaten karakterin içindedir; yalnızca harf ve özel tuşlarda ayrı sayılır.
    private var comparable: NSEvent.ModifierFlags {
        isSpecial || key.uppercased() != key ? flags : flags.subtracting(.shift)
    }
    func matches(_ other: Shortcut) -> Bool { !isEmpty && key == other.key && comparable == other.comparable }

    var label: String {
        if isEmpty { return "" }
        var s = ""
        if flags.contains(.control) { s += "⌃" }
        if flags.contains(.option) { s += "⌥" }
        if flags.contains(.shift) { s += "⇧" }
        if flags.contains(.command) { s += "⌘" }
        return s + (isSpecial ? Shortcut.special[Int(code)] ?? "?" : key.uppercased())
    }

    var carbonModifiers: UInt32 {
        var m = 0
        if flags.contains(.control) { m |= controlKey }
        if flags.contains(.option) { m |= optionKey }
        if flags.contains(.shift) { m |= shiftKey }
        if flags.contains(.command) { m |= cmdKey }
        return UInt32(m)
    }
}

/// Kısayol atanabilen her şey.
enum Action: Hashable {
    case toggle, toggleMouse, clearAll                    // her yerde geçerli
    case tool(Tool), ink(Int), sizeUp, sizeDown, undo, redo, board, mouseMode, clear, close   // çizerken geçerli

    static let global: [Action] = [.toggle, .toggleMouse, .clearAll]
    static let tools: [Action] = Tool.allCases.map { .tool($0) }
    static let colors: [Action] = (0..<6).map { .ink($0) }
    static let commands: [Action] = [.undo, .redo, .sizeUp, .sizeDown, .board, .mouseMode, .clear, .close]
    static let drawing = tools + colors + commands
    static let all = global + drawing

    var isGlobal: Bool { Action.global.contains(self) }

    var id: String {
        switch self {
        case .tool(let t): return "tool.\(t.rawValue)"
        case .ink(let i): return "ink.\(i)"
        default: return "\(self)"
        }
    }

    var title: String {
        switch self {
        case .toggle: return "Aç / kapat"
        case .toggleMouse: return "Fare modu / çizim modu"
        case .clearAll: return "Hepsini temizle"
        case .tool(let t): return t.title
        case .ink(let i): return "\(i + 1). renk"
        case .sizeUp: return "Kalınlaştır"
        case .sizeDown: return "İncelt"
        case .undo: return "Geri al"
        case .redo: return "Yinele"
        case .board: return "Beyaz / siyah tahta"
        case .mouseMode: return "Fare moduna geç"
        case .clear: return "Hepsini temizle"
        case .close: return "Kapat"
        }
    }

    var standard: Shortcut {
        switch self {
        case .toggle: return Shortcut("d", kVK_ANSI_D, [.control, .option])
        case .toggleMouse: return Shortcut("f", kVK_ANSI_F, [.control, .option])
        case .clearAll: return Shortcut("c", kVK_ANSI_C, [.control, .option])
        case .tool(let t):
            switch t {
            case .pen: return Shortcut("p", kVK_ANSI_P)
            case .highlighter: return Shortcut("h", kVK_ANSI_H)
            case .laser: return Shortcut("g", kVK_ANSI_G)
            case .line: return Shortcut("l", kVK_ANSI_L)
            case .arrow: return Shortcut("a", kVK_ANSI_A)
            case .rect: return Shortcut("r", kVK_ANSI_R)
            case .square: return Shortcut("k", kVK_ANSI_K)
            case .ellipse: return Shortcut("o", kVK_ANSI_O)
            case .text: return Shortcut("t", kVK_ANSI_T)
            case .eraser: return Shortcut("e", kVK_ANSI_E)
            case .smartEraser: return Shortcut("s", kVK_ANSI_S)
            }
        case .ink(let i):
            return Shortcut("\(i + 1)", [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6][i])
        case .sizeUp: return Shortcut("+", kVK_ANSI_Equal)
        case .sizeDown: return Shortcut("-", kVK_ANSI_Minus)
        case .undo: return Shortcut("z", kVK_ANSI_Z, .control)
        case .redo: return Shortcut("y", kVK_ANSI_Y, .control)
        case .board: return Shortcut("b", kVK_ANSI_B)
        case .mouseMode: return Shortcut(special: kVK_Space)
        case .clear: return Shortcut(special: kVK_Delete)
        case .close: return Shortcut(special: kVK_Escape)
        }
    }

    /// Başka bir şeye atanmadıkları sürece hep çalışan yedek tuşlar.
    static let fallbacks: [(Shortcut, Action)] = [
        (Shortcut("z", kVK_ANSI_Z, .command), .undo),
        (Shortcut("z", kVK_ANSI_Z, [.command, .shift]), .redo),
        (Shortcut("z", kVK_ANSI_Z, [.control, .shift]), .redo),
        (Shortcut("y", kVK_ANSI_Y, .command), .redo),
        (Shortcut("=", kVK_ANSI_Equal), .sizeUp),
        (Shortcut(special: kVK_ForwardDelete), .clear),
    ]
}

/// Kullanıcının ayarları. Her değişiklik hemen kaydedilir.
final class Prefs: ObservableObject {
    static var shared = Prefs(store: .standard)

    enum SizeKind: String, CaseIterable {
        case pen, eraser, text
        var title: String { ["pen": "Kalem ve şekiller", "eraser": "Silgi", "text": "Metin"][rawValue]! }
        var standard: [Double] {
            switch self {
            case .pen: return [2.5, 4.5, 8, 14]
            case .eraser: return [18, 34, 60, 100]
            case .text: return [18, 28, 42, 64]
            }
        }
        var range: ClosedRange<Double> {
            switch self {
            case .pen: return 1...60
            case .eraser: return 6...300
            case .text: return 10...200
            }
        }
    }

    static let standardColors = ["FF3B30", "FFCC00", "29C754", "0A85FF", "FFFFFF", "121214"]
    static let colorNames = ["Kırmızı", "Sarı", "Yeşil", "Mavi", "Beyaz", "Siyah"]

    private let store: UserDefaults
    var changed: (() -> Void)?
    var hotKeysChanged: (() -> Void)?

    @Published private(set) var custom: [String: Shortcut]
    @Published private(set) var colors: [String]
    @Published private(set) var sizes: [String: [Double]]
    @Published var pressure: Double { didSet { store.set(pressure, forKey: "pressure") } }
    @Published var smoothing: Double { didSet { store.set(smoothing, forKey: "smoothing") } }
    @Published var clearOnClose: Bool { didSet { store.set(clearOnClose, forKey: "clearOnClose") } }
    /// Araç çubuğunun ekranın sol alt köşesine göre yeri; nil ise altta ortada durur.
    var toolbarOffset: CGPoint? {
        didSet { store.set(toolbarOffset.map { [Double($0.x), Double($0.y)] }, forKey: "toolbarOffset") }
    }
    /// macOS'un kaydetmeyi reddettiği genel kısayollar.
    @Published var rejected: Set<Action> = []

    init(store: UserDefaults) {
        self.store = store
        custom = store.data(forKey: "shortcuts").flatMap { try? JSONDecoder().decode([String: Shortcut].self, from: $0) } ?? [:]
        let saved = store.stringArray(forKey: "colors") ?? []
        colors = saved.count == 6 && saved.allSatisfy { Prefs.color(hex: $0) != nil } ? saved : Prefs.standardColors
        var sizes: [String: [Double]] = [:]
        for kind in SizeKind.allCases {
            let values = store.array(forKey: "sizes.\(kind.rawValue)") as? [Double] ?? []
            sizes[kind.rawValue] = values.count == 4 && values.allSatisfy(kind.range.contains) ? values : kind.standard
        }
        self.sizes = sizes
        func number(_ key: String, _ fallback: Double, _ range: ClosedRange<Double>) -> Double {
            guard let v = store.object(forKey: key) as? Double else { return fallback }
            return min(max(v, range.lowerBound), range.upperBound)
        }
        pressure = number("pressure", 1, 0...1.3)
        smoothing = number("smoothing", 0.5, 0...1)
        clearOnClose = store.bool(forKey: "clearOnClose")
        if let p = store.array(forKey: "toolbarOffset") as? [Double], p.count == 2, p.allSatisfy(\.isFinite) { toolbarOffset = CGPoint(x: p[0], y: p[1]) }
    }

    // MARK: Kısayollar

    func shortcut(_ action: Action) -> Shortcut { custom[action.id] ?? action.standard }

    /// Çizim sırasında basılan tuşun karşılığı.
    func action(for event: NSEvent) -> Action? {
        guard let pressed = Shortcut(event: event) else { return nil }
        return Action.drawing.first { shortcut($0).matches(pressed) }
            ?? Action.fallbacks.first { $0.0.matches(pressed) }?.1
    }

    /// ⌘, ⌃ veya ⌥ içeren çizim kısayolları. Çizim boyunca sistem genelinde kaydedilir ki
    /// klavye odağı bir anlığına başka uygulamada olsa bile çalışsınlar.
    var modifiedDrawingShortcuts: [(Shortcut, Action)] {
        let own = Action.drawing.map { (shortcut($0), $0) }
        let spare = Action.fallbacks.filter { extra in !Action.all.contains { shortcut($0).matches(extra.0) } }
        return (own + spare).filter { !$0.0.isEmpty && !$0.0.flags.intersection([.control, .option, .command]).isEmpty }
    }

    enum Outcome: Equatable { case ok, needsModifier, taken(from: Action) }

    /// Atar; aynı tuş başka bir işteyse oradan alınır ki tek tuş iki iş yapmasın.
    @discardableResult
    func assign(_ new: Shortcut, to action: Action) -> Outcome {
        if action.isGlobal, !new.isEmpty, !new.isFunctionKey,
           new.flags.intersection([.control, .option, .command]).isEmpty { return .needsModifier }
        let previous = Action.all.first { $0 != action && shortcut($0).matches(new) }
        if let previous { custom[previous.id] = Shortcut.none }
        custom[action.id] = new
        saveShortcuts()
        return previous.map { .taken(from: $0) } ?? .ok
    }

    func resetShortcuts() { custom = [:]; saveShortcuts() }

    private func saveShortcuts() {
        store.set(try? JSONEncoder().encode(custom), forKey: "shortcuts")
        hotKeysChanged?()
        changed?()
    }

    // MARK: Renk ve boyut

    func nsColor(_ i: Int) -> NSColor { Prefs.color(hex: colors[i]) ?? .red }
    func colorName(_ i: Int) -> String { colors[i] == Prefs.standardColors[i] ? Prefs.colorNames[i] : "\(i + 1). renk" }

    func setColor(_ color: NSColor, at i: Int) {
        guard let c = color.usingColorSpace(.sRGB) else { return }
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        colors[i] = String(format: "%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
        store.set(colors, forKey: "colors"); changed?()
    }

    func size(_ kind: SizeKind, _ i: Int) -> Double { sizes[kind.rawValue]![i] }
    func setSize(_ value: Double, _ kind: SizeKind, _ i: Int) {
        guard value.isFinite else { return }
        sizes[kind.rawValue]![i] = min(max(value, kind.range.lowerBound), kind.range.upperBound)
        store.set(sizes[kind.rawValue], forKey: "sizes.\(kind.rawValue)"); changed?()
    }

    func resetLook() {
        colors = Prefs.standardColors; store.removeObject(forKey: "colors")
        for kind in SizeKind.allCases { sizes[kind.rawValue] = kind.standard; store.removeObject(forKey: "sizes.\(kind.rawValue)") }
        changed?()
    }

    static func color(hex: String) -> NSColor? {
        guard hex.count == 6, let v = Int(hex, radix: 16) else { return nil }
        return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }
}
