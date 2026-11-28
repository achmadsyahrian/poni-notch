import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: NotchController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installEditMenu()
        Appearance.apply()
        registerLoginItemOnce()
        controller = NotchController()
    }

    /// Aplikasi tanpa ikon Dock tidak punya menu bar sendiri, padahal Cmd+C/V/X/A diteruskan lewat menu.
    /// Menu ini tidak pernah terlihat, tapi membuat shortcut edit bekerja di kolom ketik Poni.
    private func installEditMenu() {
        let main = NSMenu()
        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        NSApp.mainMenu = main
    }

    /// Poni harus jalan sendiri tiap laptop menyala, jadi didaftarkan sekali saat pertama kali dibuka.
    /// Setelah itu pilihannya ada di Pengaturan.
    private func registerLoginItemOnce() {
        let key = "didRegisterLoginItem"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        try? SMAppService.mainApp.register()
        UserDefaults.standard.set(true, forKey: key)
    }
}

#if DEBUG
if CommandLine.arguments.contains("--selftest") {
    LyricsSelfTest.run()
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--render-previews") {
    let dir = i + 1 < CommandLine.arguments.count ? CommandLine.arguments[i + 1] : "docs/preview"
    _ = NSApplication.shared
    MainActor.assumeIsolated { PreviewRenderer.run(into: dir) }
    exit(0)
}
#endif

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
