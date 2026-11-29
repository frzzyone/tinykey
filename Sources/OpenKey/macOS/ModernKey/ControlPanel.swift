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
    var codeTable: Binding<Int> {
        Binding(get: { self.int("CodeTable") }, set: { self.app.onCodeTableChanged(Int32($0)) })
    }

    var switchKey: SwitchKey { SwitchKey(defaultsValue: Int(app.switchKeyStatus)) }
    func save(_ key: SwitchKey) { app.applySetting("SwitchKeyStatus", value: key.defaultsValue) }
    func switchKeyBit(_ bit: UInt32) -> Binding<Bool> {
        Binding(get: { self.switchKey.has(bit) },
                set: { var k = self.switchKey; k.set(bit, $0); self.save(k) })
    }
}

// MARK: - Tabs

private let inputTypes = ["Telex", "VNI", "Simple Telex 1", "Simple Telex 2"]

struct InputTab: View {
    @ObservedObject var p: Prefs
    private let codeTables = OpenKeyManager.getTableCodes() as? [String] ?? []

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
                Picker("Bảng mã", selection: p.codeTable) {
                    ForEach(codeTables.indices, id: \.self) { Text(codeTables[$0]).tag($0) }
                }
                .help("Chọn bảng mã cần gõ, thường là Unicode")
                LabeledContent("Phím chuyển") { SwitchKeyEditor(p: p) }
                Toggle("Kêu beep khi chuyển", isOn: p.switchKeyBit(SwitchKey.beep))
                    .help("Kêu tiếng beep mỗi khi chuyển chế độ, không có tác dụng với tính năng chuyển chế độ thông minh")
            }

            Section("Chính tả") {
                Toggle("Kiểm tra chính tả", isOn: p.toggle("Spelling"))
                    .help("Tính năng kiểm tra chính tả tương đối, hạn chế gõ sai từ")
                Group {
                    Toggle("Tự khôi phục phím với từ sai", isOn: p.toggle("RestoreIfInvalidWord"))
                        .help("Từ nào gõ sai với Tiếng Việt thì tự động khôi phục các phím đã gõ")
                    Toggle("Cho phép \"z w j f\" làm phụ âm", isOn: p.toggle("vAllowConsonantZFWJ"))
                        .help("Vẫn cho phép gõ các chữ z w j f làm phụ âm đầu khi bật tính năng kiểm tra chính tả")
                    Toggle("Tạm tắt chính tả bằng phím ⌃", isOn: p.toggle("vTempOffSpelling"))
                        .help("Tạm tắt kiểm tra chính tả khi gõ một từ nào đó như từ Đắk Lắk, Krông,... Kiểm tra chính tả sẽ phục hồi trở lại cho từ tiếp theo")
                }
                .disabled(!p.isOn("Spelling"))
            }

            Section("Tùy chọn") {
                Toggle("Đặt dấu oà, uý (thay vì òa, úy)", isOn: p.toggle("ModernOrthography"))
                Toggle("Sửa lỗi gợi ý (trình duyệt, Excel,...)", isOn: p.toggle("FixRecommendBrowser"))
                    .help("Sửa lỗi đúp từ trên thanh địa chỉ trình duyệt, Excel,...")
                Toggle("Viết hoa chữ cái đầu câu", isOn: p.toggle("UpperCaseFirstChar"))
                    .help("Tự động viết hoa sau dấu chấm ngắt câu và sau khi xuống dòng")
                Toggle("Chuyển chế độ thông minh", isOn: p.toggle("UseSmartSwitchKey"))
                    .help("Tự ghi nhớ chế độ Tiếng Việt / English cho từng ứng dụng")
                Toggle("Tự ghi nhớ bảng mã theo ứng dụng", isOn: p.toggle("vRememberCode"))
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

    var body: some View {
        Form {
            Section {
                Toggle("Cho phép gõ tắt", isOn: p.toggle("UseMacro"))
                    .help("Bật chế độ gõ tắt để tiết kiệm thời gian gõ")
                Toggle("Gõ tắt cả khi tắt gõ tiếng Việt", isOn: p.toggle("UseMacroInEnglishMode"))
                Toggle("Tự động viết hoa theo phím tắt", isOn: p.toggle("vAutoCapsMacro"))
                LabeledContent("Bảng gõ tắt") {
                    Button("Chỉnh sửa…") { p.app.onMacroSelected() }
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
    }
}

struct SystemTab: View {
    @ObservedObject var p: Prefs
    @State private var checking = false

    var body: some View {
        Form {
            Section {
                Toggle("Khởi động cùng macOS", isOn: p.toggle("RunOnStartup"))
                Toggle("Mở bảng này khi khởi động", isOn: p.toggle("ShowUIOnStartup"))
                Toggle("Hiện biểu tượng trên Dock", isOn: p.toggle("vShowIconOnDock"))
                Toggle("Biểu tượng đơn sắc trên thanh menu", isOn: p.toggle("GrayIcon"))
                    .help("Biểu tượng đen trắng, hợp với Dark Mode")
            }
            Section("Tương thích") {
                Toggle("Gửi từng phím", isOn: p.toggle("SendKeyStepByStep"))
                    .help("Mặc định nên tắt, với các ứng dụng gặp lỗi thì thử bật tính năng này lên")
                Toggle("Sửa lỗi trên Chromium (beta)", isOn: p.toggle("vFixChromiumBrowser"))
                    .disabled(!p.isOn("FixRecommendBrowser"))
                    .help("Cần bật \"Sửa lỗi gợi ý\" trong tab Bộ gõ")
                Toggle("Telex trên layout khác (Dvorak, Colemak, …)", isOn: p.toggle("vPerformLayoutCompat"))
            }
            Section("Cập nhật") {
                Toggle("Kiểm tra bản mới lúc khởi động", isOn: p.toggle("DontCheckUpdate", inverted: true))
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
                    Button("Thoát OpenKey Next") { NSApp.terminate(nil) }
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
            p.app.applySetting("ShowUIOnStartup", value: 0)
        }
    }
}

struct AboutTab: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text("OpenKey Next").font(.title.bold())
            Text("Bộ gõ Tiếng Việt nguồn mở cho macOS").foregroundStyle(.secondary)
            Text("Phiên bản \(Bundle.main.shortVersion) (build \(Bundle.main.build)) · \(OpenKeyManager.getBuildDate() ?? "")")
                .font(.callout).foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Link("Mã nguồn", destination: URL(string: "https://github.com/frzzyone/openkey-next")!)
                Link("Báo lỗi", destination: URL(string: "https://github.com/frzzyone/openkey-next/issues")!)
                Link("Bản phát hành", destination: URL(string: "https://github.com/frzzyone/openkey-next/releases")!)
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
        Modifier(symbol: "🌐", bit: SwitchKey.fn, help: "Globe / fn. Khi dùng 🌐 để chuyển, OpenKey Next chặn tác vụ 🌐 của macOS (emoji, đổi bộ gõ…)"),
    ]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Self.modifiers) { m in
                Toggle(m.symbol, isOn: p.switchKeyBit(m.bit)).toggleStyle(.button).help(m.help)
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

    @objc static func showAbout() {
        show()
        tabs?.selectedTabViewItemIndex = 3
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
