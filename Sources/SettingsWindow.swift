import AppKit
import SwiftUI
import ServiceManagement

/// Hangi satırın tuş beklediğini tutar; aynı anda yalnızca biri dinler.
final class Recorder: ObservableObject {
    @Published private(set) var target: Action?
    @Published var message: String?
    private var monitor: Any?
    /// Kayıt sırasında genel kısayollar susturulur ki mevcut birleşim de yakalanabilsin.
    var listening: ((Bool) -> Void)?

    func toggle(_ action: Action) {
        if target == action { stop(); return }
        stop()
        message = nil
        target = action
        listening?(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in self?.receive(e); return nil }
    }

    func receive(_ e: NSEvent) {
        guard let action = target, !e.isARepeat, let pressed = Shortcut(event: e) else { return }
        if e.keyCode == 53, action != .close { stop(); return }
        switch Prefs.shared.assign(pressed, to: action) {
        case .needsModifier:
            message = "Her yerde çalışan kısayollarda ⌃, ⌥ veya ⌘ olmalı (ya da bir F tuşu)."
            return
        case .taken(let other):
            message = "\(pressed.label) daha önce “\(other.title)” içindi. O artık boş."
        case .ok: message = nil
        }
        stop()
    }

    func stop() {
        guard target != nil else { return }
        target = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        listening?(false)
    }
}

struct SettingsView: View {
    enum Page: String, CaseIterable { case shortcuts = "Kısayollar", look = "Renk ve boyut", general = "Genel", urls = "URL'ler" }

    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var recorder: Recorder
    @State var page = Page.shortcuts
    @State private var confirmReset = false
    @State private var loginOn = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $page) { ForEach(Page.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            switch page {
            case .shortcuts: shortcuts
            case .look: look
            case .general: general
            case .urls: urls
            }
        }
        .frame(width: 520, height: 600)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: page) { _ in recorder.stop(); recorder.message = nil }
    }

    // MARK: Kısayollar

    private var shortcuts: some View {
        VStack(spacing: 0) {
            Form {
                Section("Her yerde") { ForEach(Action.global, id: \.self, content: row) }
                Section("Çizerken: araçlar") { ForEach(Action.tools, id: \.self, content: row) }
                Section("Çizerken: renkler") { ForEach(Action.colors, id: \.self, content: row) }
                Section("Çizerken: komutlar") { ForEach(Action.commands, id: \.self, content: row) }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Text(recorder.message ?? "Değiştirmek için tuşa tıkla, sonra yeni kısayola bas.")
                    .font(.callout).foregroundStyle(recorder.message == nil ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                resetButton("Kısayollar ilk haline dönsün mü?") { recorder.stop(); recorder.message = nil; prefs.resetShortcuts() }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
    }

    private func row(_ action: Action) -> some View {
        let shortcut = prefs.shortcut(action), recording = recorder.target == action
        return LabeledContent {
            HStack(spacing: 6) {
                Button { recorder.toggle(action) } label: {
                    Text(recording ? "Tuşa bas…" : shortcut.isEmpty ? "Yok" : shortcut.label)
                        .foregroundStyle(recording ? Color.white : shortcut.isEmpty ? .secondary : .primary)
                        .frame(minWidth: 84).padding(.vertical, 4).padding(.horizontal, 8)
                        .background(RoundedRectangle(cornerRadius: 6).fill(recording ? Color.accentColor : Color.primary.opacity(0.08)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(action.title) kısayolu: \(shortcut.isEmpty ? "yok" : shortcut.label)")
                Button { recorder.stop(); prefs.assign(.none, to: action) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                    .buttonStyle(.plain).help("Kısayolu kaldır")
                    .opacity(shortcut.isEmpty ? 0 : 1).disabled(shortcut.isEmpty)
            }
        } label: {
            HStack(spacing: 8) {
                if case .tool(let t) = action { Image(systemName: t.symbol).frame(width: 18) }
                if case .ink(let i) = action { Circle().fill(Color(nsColor: prefs.nsColor(i))).overlay(Circle().strokeBorder(.primary.opacity(0.2))).frame(width: 14, height: 14) }
                Text(action.title)
            }
            if prefs.rejected.contains(action) { Text("macOS bu birleşimi kabul etmedi, başka bir tane seç.").foregroundStyle(.red) }
        }
    }

    // MARK: Renk ve boyut

    private var look: some View {
        VStack(spacing: 0) {
            Form {
                Section("Renkler") {
                    ForEach(0..<6, id: \.self) { i in
                        ColorPicker(prefs.colorName(i), selection: Binding(
                            get: { Color(nsColor: prefs.nsColor(i)) },
                            set: { prefs.setColor(NSColor($0), at: i) }), supportsOpacity: false)
                    }
                }
                Section("Boyutlar (çubuktaki dört nokta, küçükten büyüğe)") {
                    ForEach(Prefs.SizeKind.allCases, id: \.self) { kind in
                        LabeledContent(kind.title) {
                            HStack(spacing: 8) {
                                ForEach(0..<4, id: \.self) { i in
                                    TextField("", value: Binding(get: { prefs.size(kind, i) }, set: { prefs.setSize($0, kind, i) }),
                                              format: .number.precision(.fractionLength(0...1)))
                                        .textFieldStyle(.roundedBorder).labelsHidden().multilineTextAlignment(.trailing).frame(width: 54)
                                        .accessibilityLabel("\(kind.title) boyut \(i + 1)")
                                }
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Text("Yeni renkler bundan sonraki çizimlerde geçerli olur.").font(.callout).foregroundStyle(.secondary)
                Spacer()
                resetButton("Renkler ve boyutlar ilk haline dönsün mü?") { prefs.resetLook() }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
    }

    // MARK: Genel

    private var general: some View {
        Form {
            Section("Kalem") {
                slider("Basınç hassasiyeti", $prefs.pressure, 0...1.3, "Kapalı", "Yüksek")
                slider("Çizgi yumuşatma", $prefs.smoothing, 0...1, "Kapalı", "Yüksek")
            }
            Section("Davranış") {
                Toggle("Kapatınca çizimleri temizle", isOn: $prefs.clearOnClose)
                Toggle("Bilgisayar açılınca başlat", isOn: Binding(get: { loginOn }, set: setLogin))
                if let loginError { Text(loginError).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .onAppear { loginOn = SMAppService.mainApp.status == .enabled }
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ low: String, _ high: String) -> some View {
        LabeledContent(title) {
            Slider(value: value, in: range) { Text(title) } minimumValueLabel: { Text(low).font(.caption) } maximumValueLabel: { Text(high).font(.caption) }
                .labelsHidden().frame(width: 270)
        }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch { loginError = error.localizedDescription }
        loginOn = SMAppService.mainApp.status == .enabled
    }

    // MARK: URL'ler

    private static let urlList: [(String, String)] = [
        ("Aç / kapat", "toggle"), ("Aç", "ac"), ("Kapat", "kapat"), ("Fare / çizim modu", "fare"),
        ("Hepsini temizle", "temizle"), ("Geri al", "geri"), ("Yinele", "ileri"), ("Beyaz / siyah tahta", "tahta"),
        ("Ayarlar", "ayarlar"),
    ]

    private var urls: some View {
        Form {
            Section("Komutlar") { ForEach(Self.urlList, id: \.1) { urlRow($0.0, $0.1) } }
            Section("Araçlar") {
                ForEach(Tool.allCases, id: \.self) { t in
                    urlRow(t.title, "arac/" + (Tool.names.first { $0.value == t }?.key ?? ""))
                }
            }
            Section("Renk ve kalınlık") {
                ForEach(0..<6, id: \.self) { urlRow(prefs.colorName($0), "renk/\($0 + 1)") }
                ForEach(1..<5, id: \.self) { urlRow("Kalınlık \($0)", "kalinlik/\($0)") }
            }
        }
        .formStyle(.grouped)
    }

    private func urlRow(_ title: String, _ path: String) -> some View {
        LabeledContent(title) {
            HStack {
                Text("drawonscreen://\(path)").font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString("drawonscreen://\(path)", forType: .string) } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.borderless).help("Kopyala").accessibilityLabel("\(title) URL'sini kopyala")
            }
        }
    }

    private func resetButton(_ question: String, _ action: @escaping () -> Void) -> some View {
        Button("Sıfırla…") { confirmReset = true }
            .confirmationDialog(question, isPresented: $confirmReset) {
                Button("Sıfırla", role: .destructive, action: action)
                Button("Vazgeç", role: .cancel) {}
            }
    }
}

final class SettingsWindow: NSWindow, NSWindowDelegate {
    let recorder = Recorder()
    var closed: (() -> Void)?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: 600), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        title = "DrawOnScreen Ayarları"
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView: SettingsView(recorder: recorder))
        delegate = self
        center()
    }
    func windowDidResignKey(_ notification: Notification) { recorder.stop() }
    func windowWillClose(_ notification: Notification) {
        makeFirstResponder(nil)   // yarım kalan sayı girişini kaydeder
        recorder.stop()
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.orderOut(nil) }
        closed?()
    }
}
