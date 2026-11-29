//
//  ControlPanel.swift
//  OpenKey
//
//  The settings window. Every value is read straight from NSUserDefaults and written through
//  AppDelegate.applySetting, which also updates the engine's globals and side effects.
//

import SwiftUI

// MARK: - Model

final class Prefs: ObservableObject {
    private var observer: NSObjectProtocol?
    var app: AppDelegate { NSApp.delegate as! AppDelegate }

    init() {
        // Redraw on any change, including ones made from the menu bar or the switch hotkey.
        observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.objectWillChange.send() }
    }

    func int(_ key: String) -> Int { UserDefaults.standard.integer(forKey: key) }
    func isOn(_ key: String) -> Bool { int(key) != 0 }

    func toggle(_ key: String, inverted: Bool = false) -> Binding<Bool> {
        Binding(get: { self.isOn(key) != inverted },
                set: { self.app.applySetting(key, value: ($0 != inverted) ? 1 : 0) })
    }

    var vietnamese: Binding<Bool> {
        Binding(get: { self.int("InputMethod") == 1 },
                set: { if $0 != (self.int("InputMethod") == 1) { self.app.onInputMethodSelected() } })
    }
    var inputType: Binding<Int> {
        Binding(get: { self.int("InputType") }, set: { self.app.onInputTypeSelectedIndex(Int32($0)) })
    }

    var switchKey: SwitchKey { SwitchKey(defaultsValue: Int(app.switchKeyStatus)) }
    func save(_ key: SwitchKey) {
        guard key.isUsable else { objectWillChange.send(); return } // toggle snaps back
        app.applySetting("SwitchKeyStatus", value: key.defaultsValue)
    }
    func switchKeyBit(_ bit: UInt32) -> Binding<Bool> {
        Binding(get: { self.switchKey.has(bit) },
                set: { var k = self.switchKey; k.set(bit, $0); self.save(k) })
    }
}

// MARK: - Tabs

private let inputTypes = ["Telex", "VNI", "Simple Telex 1", "Simple Telex 2"]

struct InputTab: View {
    @ObservedObject var p: Prefs

    var body: some View {
        Form {
            Section {
                Picker("Chế độ gõ", selection: p.vietnamese) {
                    Text("Tiếng Việt").tag(true)
                    Text("English").tag(false)
                }
                .pickerStyle(.segmented)
                Picker("Kiểu gõ", selection: p.inputType) {
                    ForEach(inputTypes.indices, id: \.self) { Text(inputTypes[$0]).tag($0) }
                }
                .help("Lựa chọn kiểu gõ của bạn")
                LabeledContent("Phím chuyển") { SwitchKeyEditor(p: p) }
            }

            Section("Chính tả") {
                Toggle("Kiểm tra chính tả", isOn: p.toggle("Spelling"))
                    .help("Tính năng kiểm tra chính tả tương đối, hạn chế gõ sai từ")
                Group {
                    Toggle("Tự khôi phục phím với từ sai", isOn: p.toggle("RestoreIfInvalidWord"))
                        .help("Từ nào gõ sai với Tiếng Việt thì tự động khôi phục các phím đã gõ")
                    Toggle("Tạm tắt chính tả bằng phím ⌃", isOn: p.toggle("vTempOffSpelling"))
                        .help("Tạm tắt kiểm tra chính tả khi gõ một từ nào đó như từ Đắk Lắk, Krông,... Kiểm tra chính tả sẽ phục hồi trở lại cho từ tiếp theo")
                }
                .disabled(!p.isOn("Spelling"))
            }

            Section("Tùy chọn") {
                Toggle("Đặt dấu oà, uý (thay vì òa, úy)", isOn: p.toggle("ModernOrthography"))
                Toggle("Viết hoa chữ cái đầu câu", isOn: p.toggle("UpperCaseFirstChar"))
                    .help("Tự động viết hoa sau dấu chấm ngắt câu và sau khi xuống dòng")
                Toggle("Chuyển chế độ thông minh", isOn: p.toggle("UseSmartSwitchKey"))
                    .help("Tự ghi nhớ chế độ Tiếng Việt / English cho từng ứng dụng")
                Toggle("Tạm tắt bộ gõ bằng phím ⌘", isOn: p.toggle("vTempOffOpenKey"))
                    .help("Bằng cách bấm phím Command, bộ gõ sẽ tạm ngừng hoạt động cho tới khi bạn gõ 1 từ mới.")
                Toggle("Tắt tiếng Việt khi bộ gõ hệ thống khác tiếng Anh", isOn: p.toggle("vOtherLanguage"))
            }
        }
        .panelForm()
    }
}

struct MacroTab: View {
    @ObservedObject var p: Prefs
    @State private var macros = MacroTab.load()
    @State private var name = ""
    @State private var content = ""
    @State private var search = ""
    @FocusState private var nameFocused: Bool

    private static func load() -> [[String]] {
        MacroList().sorted { $0[0].localizedStandardCompare($1[0]) == .orderedAscending }
    }
    private var exists: Bool { macros.contains { $0[0] == name } }
    private var shown: [[String]] {
        search.isEmpty ? macros : macros.filter { $0[0].localizedCaseInsensitiveContains(search) || $0[1].localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField("Gõ tắt", text: $name, prompt: Text("ko"))
                        .frame(width: 100)
                        .focused($nameFocused)
                    TextField("Thay bằng", text: $content, prompt: Text("không"))
                    Button(exists ? "Sửa" : "Thêm", action: save)
                        .disabled(name.isEmpty || content.isEmpty)
                }
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
                if macros.count > 10 {
                    TextField("Tìm", text: $search, prompt: Text("Tìm gõ tắt"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                }
                ForEach(shown, id: \.self) { macro in
                    HStack {
                        Text(macro[0]).fontWeight(.medium)
                        Spacer()
                        Text(macro[1]).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                        Button { MacroDelete(macro[0]); reload() } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Xoá \(macro[0])")
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { name = macro[0]; content = macro[1]; nameFocused = true }
                    .accessibilityElement(children: .combine)
                    .accessibilityAction(named: "Sửa") { name = macro[0]; content = macro[1]; nameFocused = true }
                }
                if macros.isEmpty {
                    Text("Chưa có gõ tắt nào. Ví dụ: ko → không, Ko → Không, KO → KHÔNG.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Bảng gõ tắt")
            } footer: {
                HStack {
                    Spacer()
                    Button("Nhập…", action: importFile)
                    Button("Xuất…", action: exportFile).disabled(macros.isEmpty)
                }
            }
            Section("Gõ nhanh") {
                Toggle("cc=ch, gg=gi, kk=kh, nn=ng, qq=qu, pp=ph, tt=th", isOn: p.toggle("QuickTelex"))
                Toggle("Phụ âm đầu: f→ph, j→gi, w→qu", isOn: p.toggle("vQuickStartConsonant"))
                    .help("Ví dụ: fải→phải, jảng→giảng, wên→quên")
                Toggle("Phụ âm cuối: g→ng, h→nh, k→ch", isOn: p.toggle("vQuickEndConsonant"))
                    .help("Ví dụ: trươg→trương, nhah→nhanh, bák→bách")
            }
        }
        .panelForm()
        .onAppear { nameFocused = true }
    }

    private func reload() { macros = Self.load() }

    private func save() {
        guard !name.isEmpty, !content.isEmpty else { return }
        guard MacroSet(name, content) else {
            let alert = NSAlert()
            alert.messageText = "Gõ tắt quá dài"
            alert.informativeText = "Phần gõ tắt tối đa khoảng 80 chữ tiếng Việt (255 byte); phần thay bằng tối đa 65.535 byte."
            alert.runModal()
            return
        }
        name = ""
        content = ""
        reload()
        nameFocused = true
    }

    private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText]
        panel.message = "Chọn file gõ tắt (định dạng UniKey/OpenKey)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var append = true
        if !macros.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Giữ lại các gõ tắt hiện có?"
            alert.informativeText = "Chọn “Thay thế” để xoá bảng hiện tại trước khi nhập."
            alert.addButton(withTitle: "Giữ lại")
            alert.addButton(withTitle: "Thay thế")
            append = alert.runModal() == .alertFirstButtonReturn
        }
        MacroImport(url.path, append)
        reload()
    }

    private func exportFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "GoTat.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        MacroExport(url.path)
    }
}

struct SystemTab: View {
    @ObservedObject var p: Prefs
    @State private var checking = false

    var body: some View {
        Form {
            Section {
                Toggle("Khởi động cùng macOS", isOn: p.toggle("RunOnStartup"))
            }
            Section("Cập nhật") {
                LabeledContent("Phiên bản \(Bundle.main.shortVersion)") {
                    Button(checking ? "Đang kiểm tra…" : "Kiểm tra ngay") {
                        checking = true
                        OpenKeyManager.checkNewVersion(NSApp.keyWindow) { checking = false }
                    }
                    .disabled(checking)
                }
            }
            Section {
                HStack {
                    Button("Khôi phục mặc định…", action: resetDefaults)
                    Spacer()
                    Button("Thoát Tinykey") { NSApp.terminate(nil) }
                }
            }
        }
        .panelForm()
    }

    private func resetDefaults() {
        let alert = NSAlert()
        alert.messageText = "Bạn có chắc chắn muốn thiết lập lại cấu hình mặc định?"
        alert.addButton(withTitle: "Có")
        alert.addButton(withTitle: "Không")
        guard let window = NSApp.keyWindow else { return }
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            p.app.loadDefaultConfig()
        }
    }
}

struct AboutTab: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text("Tinykey").font(.title.bold())
            Text("Bộ gõ Tiếng Việt nguồn mở cho macOS").foregroundStyle(.secondary)
            Text("Phiên bản \(Bundle.main.shortVersion) (build \(Bundle.main.build)) · \(OpenKeyManager.getBuildDate() ?? "")")
                .font(.callout).foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Link("Mã nguồn", destination: URL(string: "https://github.com/frzzyone/tinykey")!)
                Link("Báo lỗi", destination: URL(string: "https://github.com/frzzyone/tinykey/issues")!)
                Link("Bản phát hành", destination: URL(string: "https://github.com/frzzyone/tinykey/releases")!)
            }
            .padding(.top, 6)
            HStack(spacing: 4) {
                Text("Dựa trên")
                Link("OpenKey", destination: URL(string: "https://github.com/tuyenvm/OpenKey")!)
                Text("của Mai Vũ Tuyên · GPL-3.0")
            }
            .font(.caption).foregroundStyle(.tertiary)
        }
        .padding(28)
        .frame(width: 500)
    }
}

// MARK: - Switch key editor

private struct Modifier: Identifiable {
    let symbol: String, bit: UInt32, help: String
    var name: String { help.components(separatedBy: ".").first ?? help }
    var id: UInt32 { bit }
}

struct SwitchKeyEditor: View {
    @ObservedObject var p: Prefs
    @State private var monitor: Any?
    @State private var resignObserver: NSObjectProtocol?

    private static let modifiers = [
        Modifier(symbol: "⌃", bit: SwitchKey.control, help: "Control"),
        Modifier(symbol: "⌥", bit: SwitchKey.option, help: "Option"),
        Modifier(symbol: "⌘", bit: SwitchKey.command, help: "Command"),
        Modifier(symbol: "⇧", bit: SwitchKey.shift, help: "Shift"),
        Modifier(symbol: "🌐", bit: SwitchKey.fn, help: "Globe / fn. Khi dùng 🌐 để chuyển, Tinykey chặn tác vụ 🌐 của macOS (emoji, đổi bộ gõ…)"),
    ]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Self.modifiers) { m in
                Toggle(m.symbol, isOn: p.switchKeyBit(m.bit)).toggleStyle(.button).help(m.help)
                    .accessibilityLabel(m.name)
            }
            Button(monitor != nil ? "Nhấn phím…" : (p.switchKey.keyLabel.isEmpty ? "—" : p.switchKey.keyLabel)) {
                monitor == nil ? record() : stop()
            }
            .frame(minWidth: 80)
            .help("Bấm rồi nhấn phím muốn dùng. Delete: chỉ dùng phím bổ trợ. Esc: huỷ.")
        }
        .onDisappear(perform: stop)
    }

    private func record() {
        guard let window = NSApp.keyWindow else { return }
        p.app.setRecordingHotKey(true) // engine passes keys through untouched meanwhile
        // Leaving the window (other app, other OpenKey window, close) cancels recording,
        // otherwise the engine would stay paused for every app.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { _ in stop() }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === window else { stop(); return event }
            var key = p.switchKey
            switch event.keyCode {
            case 53: break // Esc: cancel
            case 51, 117: // Delete / Forward Delete: modifiers only
                key.setKey(code: SwitchKey.noKey, character: SwitchKey.noKey); p.save(key)
            default:
                key.setKey(code: UInt8(truncatingIfNeeded: event.keyCode),
                           character: event.charactersIgnoringModifiers?.utf8.first ?? 0)
                if !key.isUsable { key.set(SwitchKey.option, true) } // a bare letter can't be the switch key
                p.save(key)
            }
            stop()
            return nil
        }
    }

    private func stop() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        if let o = resignObserver { NotificationCenter.default.removeObserver(o) }
        monitor = nil
        resignObserver = nil
        p.app.setRecordingHotKey(false)
    }
}

// MARK: - Window

private extension View {
    func panelForm() -> some View {
        formStyle(.grouped)
            .toggleStyle(.switch)
            .frame(width: 500)
            // Size to content, but scroll rather than grow past the screen (title bar + toolbar ≈ 110pt).
            .frame(maxHeight: max(300, (NSScreen.main?.visibleFrame.height ?? 800) - 110))
            .fixedSize(horizontal: false, vertical: true)
    }
}

private extension Bundle {
    var shortVersion: String { object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
    var build: String { object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "" }
}

@objc final class ControlPanel: NSObject {
    private static var window: NSWindow?
    private static var tabs: NSTabViewController?

    /// 0 Bộ gõ · 1 Gõ tắt · 2 Hệ thống · 3 Thông tin
    @objc static func show(tab: Int) {
        show()
        tabs?.selectedTabViewItemIndex = tab
    }

    @objc static func show() {
        if window == nil {
            let prefs = Prefs()
            let tabs = NSTabViewController()
            Self.tabs = tabs
            tabs.tabStyle = .toolbar
            func add<V: View>(_ title: String, _ symbol: String, _ view: V) {
                let host = NSHostingController(rootView: view)
                host.sizingOptions = .preferredContentSize
                host.title = title
                let item = NSTabViewItem(viewController: host)
                item.label = title
                item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
                tabs.addTabViewItem(item)
            }
            add("Bộ gõ", "keyboard", InputTab(p: prefs))
            add("Gõ tắt", "text.badge.plus", MacroTab(p: prefs))
            add("Hệ thống", "gearshape", SystemTab(p: prefs))
            add("Thông tin", "info.circle", AboutTab())

            let w = NSWindow(contentViewController: tabs)
            w.styleMask = [.titled, .closable]
            w.toolbarStyle = .preference
            w.isReleasedWhenClosed = false
            w.level = .floating
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    @objc static func close() { window?.close() }
}
