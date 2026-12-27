import AppKit

enum Tool: String, CaseIterable {
    case pen, highlighter, laser, line, arrow, rect, square, ellipse, text, eraser, smartEraser

    var title: String {
        switch self {
        case .pen: return "Kalem"
        case .highlighter: return "Fosforlu kalem"
        case .laser: return "Kaybolan kalem"
        case .line: return "Çizgi"
        case .arrow: return "Ok"
        case .rect: return "Dikdörtgen"
        case .square: return "Kare"
        case .ellipse: return "Yuvarlak"
        case .text: return "Metin"
        case .eraser: return "Silgi"
        case .smartEraser: return "Akıllı silgi"
        }
    }
    var symbol: String {
        switch self {
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .laser: return "wand.and.rays"
        case .line: return "line.diagonal"
        case .arrow: return "arrow.up.right"
        case .rect: return "rectangle"
        case .square: return "square"
        case .ellipse: return "circle"
        case .text: return "textformat"
        case .eraser: return "eraser"
        case .smartEraser: return "eraser.fill"
        }
    }
    var hint: String {
        switch self {
        case .ellipse, .rect: return " – Shift: eşit kenar"
        case .line, .arrow: return " – Shift: düz açı"
        case .laser: return " – çizdiğin birkaç saniyede silinir"
        case .eraser: return " – sadece geçtiğin yeri siler"
        case .smartEraser: return " – dokunduğun şeyin tamamını siler"
        default: return ""
        }
    }
    static let names: [String: Tool] = [
        "kalem": .pen, "fosforlu": .highlighter, "kaybolan": .laser, "cizgi": .line, "ok": .arrow, "dikdortgen": .rect,
        "kare": .square, "yuvarlak": .ellipse, "metin": .text, "silgi": .eraser, "akilli-silgi": .smartEraser,
    ]
    var isShape: Bool { [.line, .arrow, .rect, .square, .ellipse].contains(self) }
}

let inkSlugs = ["kirmizi", "sari", "yesil", "mavi", "beyaz", "siyah"]

func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
func segmentDistance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
    let dx = b.x - a.x, dy = b.y - a.y, len = dx * dx + dy * dy
    guard len > 0 else { return dist(p, a) }
    let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len))
    return dist(p, CGPoint(x: a.x + t * dx, y: a.y + t * dy))
}

/// Ekrandaki tek bir nesne. Çizilirken büyür, geçmişe eklendikten sonra değişmez.
final class Item {
    let tool: Tool
    let color: NSColor
    let width: CGFloat          // kalem kalınlığı, silgi çapı ya da yazı boyutu
    let display: CGDirectDisplayID
    var points: [CGPoint] = []
    var widths: [CGFloat] = []  // yalnızca kalem: basınca göre kalınlık
    var text = ""
    private(set) var bounds: CGRect = .null

    init(tool: Tool, color: NSColor, width: CGFloat, display: CGDirectDisplayID) {
        self.tool = tool; self.color = color; self.width = width; self.display = display
    }

    static func font(_ size: CGFloat) -> NSFont { .systemFont(ofSize: size, weight: .semibold) }
    static func attributes(size: CGFloat, color: NSColor) -> [NSAttributedString.Key: Any] {
        [.font: font(size), .foregroundColor: color]
    }
    var attributed: NSAttributedString {
        NSAttributedString(string: text, attributes: Item.attributes(size: width, color: color))
    }

    private var pad: CGFloat {
        switch tool {
        case .pen, .laser: return width * 0.8 + 3
        case .arrow: return headLength + 3
        default: return width / 2 + 3
        }
    }
    private var headLength: CGFloat { max(16, width * 4) }

    func add(_ p: CGPoint, width w: CGFloat) {
        points.append(p); widths.append(w)
        bounds = bounds.union(CGRect(origin: p, size: .zero).insetBy(dx: -pad, dy: -pad))
    }

    func setShape(from a: CGPoint, to b: CGPoint) {
        points = [a, b]
        bounds = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
            .insetBy(dx: -pad, dy: -pad)
    }

    func setText(_ s: String, at p: CGPoint) {
        text = s; points = [p]
        let size = attributed.boundingRect(with: CGSize(width: 1e5, height: 1e5), options: .usesLineFragmentOrigin).size
        bounds = CGRect(origin: p, size: size).insetBy(dx: -4, dy: -4)
    }

    /// Son eklenen noktanın değiştirdiği bölge; sadece burası yeniden çizilir.
    var tailRect: CGRect {
        points.suffix(4).reduce(CGRect.null) {
            $0.union(CGRect(origin: $1, size: .zero).insetBy(dx: -pad, dy: -pad))
        }
    }

    private var rect: CGRect {
        CGRect(x: min(points[0].x, points[1].x), y: min(points[0].y, points[1].y),
               width: abs(points[0].x - points[1].x), height: abs(points[0].y - points[1].y))
    }

    private var smoothPath: CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        if points.count == 1 { path.addLine(to: first) }
        for i in 1..<max(points.count, 1) where i < points.count - 1 {
            path.addQuadCurve(to: mid(points[i], points[i + 1]), control: points[i])
        }
        if points.count > 1 { path.addLine(to: points[points.count - 1]) }
        return path
    }

    private var shapePath: CGPath {
        let path = CGMutablePath()
        guard points.count == 2 else { return path }
        switch tool {
        case .rect, .square: path.addRect(rect)
        case .ellipse: path.addEllipse(in: rect)
        default: path.move(to: points[0]); path.addLine(to: points[1])
        }
        return path
    }

    func draw(_ ctx: CGContext, dirty: CGRect) {
        guard !points.isEmpty, bounds.intersects(dirty) else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.setStrokeColor(color.cgColor); ctx.setFillColor(color.cgColor)
        ctx.setLineWidth(width)

        switch tool {
        case .pen, .laser: drawPen(ctx, dirty)
        case .highlighter:
            ctx.setStrokeColor(color.withAlphaComponent(0.4).cgColor)
            ctx.addPath(smoothPath); ctx.strokePath()
        case .eraser:
            ctx.setBlendMode(.clear)
            ctx.addPath(smoothPath); ctx.strokePath()
        case .rect, .square, .ellipse, .line:
            
            ctx.addPath(shapePath); ctx.strokePath()
        case .arrow: drawArrow(ctx)
        case .text:
            attributed.draw(with: CGRect(origin: points[0], size: CGSize(width: 1e5, height: 1e5)),
                            options: .usesLineFragmentOrigin)
        case .smartEraser: break
        }
    }

    private func drawPen(_ ctx: CGContext, _ dirty: CGRect) {
        let n = points.count
        if n == 1 {
            let r = max(widths[0], 2) / 2
            ctx.fillEllipse(in: CGRect(x: points[0].x - r, y: points[0].y - r, width: 2 * r, height: 2 * r))
            return
        }
        var from = points[0]
        for i in 1..<n {
            let last = i == n - 1
            let control = points[i], to = last ? points[i] : mid(points[i], points[i + 1])
            let w = widths[i]
            let box = CGRect(x: min(from.x, control.x, to.x), y: min(from.y, control.y, to.y),
                             width: max(from.x, control.x, to.x) - min(from.x, control.x, to.x),
                             height: max(from.y, control.y, to.y) - min(from.y, control.y, to.y))
                .insetBy(dx: -w, dy: -w)
            if box.intersects(dirty) {
                ctx.setLineWidth(w)
                ctx.move(to: from)
                if last { ctx.addLine(to: to) } else { ctx.addQuadCurve(to: to, control: control) }
                ctx.strokePath()
            }
            from = to
        }
    }

    private func drawArrow(_ ctx: CGContext) {
        let a = points[0], b = points[1], len = dist(a, b)
        guard len > 1 else { return }
        let ux = (b.x - a.x) / len, uy = (b.y - a.y) / len
        let head = min(headLength, len), half = head * 0.42
        let base = CGPoint(x: b.x - ux * head, y: b.y - uy * head)
        ctx.move(to: a); ctx.addLine(to: CGPoint(x: base.x + ux, y: base.y + uy)); ctx.strokePath()
        ctx.move(to: b)
        ctx.addLine(to: CGPoint(x: base.x - uy * half, y: base.y + ux * half))
        ctx.addLine(to: CGPoint(x: base.x + uy * half, y: base.y - ux * half))
        ctx.closePath(); ctx.fillPath()
    }

    func hit(_ p: CGPoint, radius: CGFloat) -> Bool {
        guard !points.isEmpty, bounds.insetBy(dx: -radius, dy: -radius).contains(p) else { return false }
        switch tool {
        case .text: return true
        case .smartEraser, .eraser, .laser: return false
        case .pen, .highlighter:
            let r = radius + width / 2
            if points.count == 1 { return dist(p, points[0]) <= r }
            return (1..<points.count).contains { segmentDistance(p, points[$0 - 1], points[$0]) <= r }
        default:
            return shapePath.copy(strokingWithWidth: width + 2 * radius, lineCap: .round, lineJoin: .round, miterLimit: 10)
                .contains(p)
        }
    }

    /// Normal silgi bu noktayı silmiş mi?
    func erases(_ p: CGPoint) -> Bool {
        guard tool == .eraser, bounds.contains(p) else { return false }
        if points.count == 1 { return dist(p, points[0]) <= width / 2 }
        return (1..<points.count).contains { segmentDistance(p, points[$0 - 1], points[$0]) <= width / 2 }
    }
}

final class Model: ObservableObject {
    enum Mode { case off, draw, mouse }
    /// Çizimin arkasındaki düz zemin.
    enum Board: CaseIterable {
        case none, white, black
        var next: Board { self == .none ? .white : self == .white ? .black : .none }
    }

    @Published var tool: Tool = .pen { didSet { settingsChanged?() } }
    @Published var ink = 0 { didSet { settingsChanged?() } }
    @Published var size = 1 { didSet { settingsChanged?() } }
    @Published var mode: Mode = .off { didSet { boardChanged?() } }
    @Published var board: Board = .none { didSet { boardChanged?() } }
    @Published private(set) var items: [Item] = []
    @Published private(set) var undoStack: [[Item]] = []
    @Published private(set) var redoStack: [[Item]] = []

    var settingsChanged: (() -> Void)?
    var itemsChanged: (() -> Void)?
    var boardChanged: (() -> Void)?

    var color: NSColor { Prefs.shared.nsColor(ink) }

    func width(for tool: Tool) -> CGFloat {
        let prefs = Prefs.shared
        switch tool {
        case .highlighter: return prefs.size(.pen, size) * 4 + 4
        case .eraser: return prefs.size(.eraser, size)
        case .text: return prefs.size(.text, size)
        default: return prefs.size(.pen, size)
        }
    }

    /// Her değişiklik tek bir geri alma adımıdır.
    func replaceItems(_ new: [Item]) {
        undoStack.append(items)
        if undoStack.count > 300 { undoStack.removeFirst() }
        redoStack = []
        items = new
        itemsChanged?()
    }
    func add(_ item: Item) { replaceItems(items + [item]) }
    func clear() { if !items.isEmpty { replaceItems([]) } }
    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(items); items = previous; itemsChanged?()
    }
    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(items); items = next; itemsChanged?()
    }

    /// Verilen noktadaki en üstteki görünür nesne.
    func topItem(at p: CGPoint, display: CGDirectDisplayID, radius: CGFloat, in list: [Item]? = nil) -> Item? {
        for item in (list ?? items).reversed() where item.display == display {
            if item.erases(p) { return nil }
            if item.hit(p, radius: radius) { return item }
        }
        return nil
    }
}
