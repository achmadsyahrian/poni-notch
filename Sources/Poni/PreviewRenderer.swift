#if DEBUG
import AppKit
import SwiftUI

/// Merender gambar preview README dengan data contoh fiktif (tanpa data pribadi).
/// Jalankan: `swift run Poni --render-previews docs/preview`
@MainActor
enum PreviewRenderer {
    static func run(into dir: String) {
        PreviewMode.active = true
        let out = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        UserDefaults.standard.set(LyricsMode.panel.rawValue, forKey: "lyrics")
        UserDefaults.standard.set(Language.en.rawValue, forKey: "language")

        // Panel terbuka per tab
        shot(out, "hero", look: .onyx, dark: true, tab: .media)
        shot(out, "media-glass", look: .glass, dark: true, tab: .media)
        shot(out, "media-poni", look: .poni, dark: true, tab: .media)
        shot(out, "media-onyx-light", look: .onyx, dark: false, tab: .media)
        shot(out, "calendar", look: .glass, dark: true, tab: .calendar)
        shot(out, "shelf", look: .onyx, dark: true, tab: .shelf)
        shot(out, "clipboard", look: .poni, dark: true, tab: .clipboard)
        shot(out, "claude", look: .poni, dark: true, tab: .claude)
        shot(out, "settings", look: .glass, dark: false, tab: .settings)

        // Notch tertutup: media, lirik, notifikasi
        closed(out, "closed-live", look: .onyx, notice: nil)
        UserDefaults.standard.set(LyricsMode.both.rawValue, forKey: "lyrics")
        closed(out, "closed-lyrics", look: .onyx, notice: nil)
        UserDefaults.standard.set(LyricsMode.panel.rawValue, forKey: "lyrics")
        closed(out, "notice-charge", look: .onyx, notice: .charge(battery: 82))
        closed(out, "notice-volume", look: .onyx, notice: .volume(level: 0.6, muted: false))
        closed(out, "notice-bluetooth", look: .onyx, notice: .bluetooth(name: "Wireless Mouse", device: .mouse, connected: true, battery: 74))
        closed(out, "notice-claude", look: .poni, notice: .claude(project: "poni", needsPermission: true))
        print("✓ Preview tersimpan di \(out.path)")
    }

    // MARK: Data contoh

    private static func makeModel() -> NotchModel {
        let m = NotchModel()
        m.notch = CGSize(width: 185, height: 32)
        m.media.preview(title: "Golden Hour Drive", artist: "Nadia Rae — Coastline", playing: true,
                        duration: 214, elapsed: 83, artwork: artwork(), tint: Color(hex: 0xF4B860),
                        bundleID: "com.spotify.client")
        m.media.lyrics.preview([
            .init(time: 70, text: "Windows down, the city fading out"),
            .init(time: 80, text: "We chase the light till it runs out"),
            .init(time: 88, text: "Every mile a little louder now")
        ])
        m.stats.preview(ram: 5.1, battery: 82, charging: true)
        let today = Calendar.current.startOfDay(for: Date())
        let at: (Int, Int) -> Date = { h, mi in today.addingTimeInterval(TimeInterval(h * 3600 + mi * 60)) }
        m.calendar.preview([
            .init(id: "1", title: "Team sync", start: at(15, 0), end: at(15, 30), allDay: false,
                  location: "Google Meet", color: Color(hex: 0x0A84FF)),
            .init(id: "2", title: "Code review: checkout flow", start: at(16, 0), end: at(17, 0), allDay: false,
                  location: nil, color: Color(hex: 0xFF9F0A)),
            .init(id: "3", title: "Gym", start: at(19, 30), end: at(20, 30), allDay: false,
                  location: nil, color: Color(hex: 0x30D158))
        ])
        m.shelf.preview(["Proposal-Draft.pdf", "mockup-home.png", "Meeting-Notes.docx", "assets-export.zip", "invoice-nov.pdf"]
            .map { URL(fileURLWithPath: "/tmp/poni-preview/\($0)") })
        let now = Date()
        m.clipboard.preview(
            pinned: [.init(kind: .text, text: "php artisan optimize:clear", image: nil, date: now.addingTimeInterval(-7200))],
            items: [
                .init(kind: .link, text: "https://github.com/achmadsyahrian/poni-notch", image: nil, date: now.addingTimeInterval(-120)),
                .init(kind: .text, text: "Meeting moved to 3 PM, link coming soon", image: nil, date: now.addingTimeInterval(-540)),
                .init(kind: .text, text: "SELECT * FROM orders WHERE status = 'pending';", image: nil, date: now.addingTimeInterval(-1500)),
                .init(kind: .link, text: "http://localhost:8000/dashboard", image: nil, date: now.addingTimeInterval(-3900))
            ])
        m.sessions.preview([
            .init(id: "a", project: "shop-api", state: .ask, detail: "Needs permission: Bash", updated: now.addingTimeInterval(-30), workingSince: nil),
            .init(id: "b", project: "poni", state: .working, detail: "Running Edit", updated: now, workingSince: now),
            .init(id: "c", project: "blog", state: .done, detail: "Done", updated: now.addingTimeInterval(-600), workingSince: nil)
        ])
        m.ask.preview(question: "Artisan command to create a migration?",
                      answer: "```bash\nphp artisan make:migration create_orders_table\n```\nAdd `--create=orders` to scaffold the table schema too.",
                      usage: 6)
        m.launcher.preview(["blog", "shop-api", "dashboard", "poni", "portfolio"].map { "/Users/dev/Sites/\($0)" })
        m.mysql.preview(running: true)
        return m
    }

    /// Sampul album abstrak buatan sendiri.
    private static func artwork() -> NSImage {
        NSImage(size: NSSize(width: 300, height: 300), flipped: false) { rect in
            NSGradient(colors: [NSColor(red: 0.98, green: 0.62, blue: 0.33, alpha: 1),
                                NSColor(red: 0.55, green: 0.18, blue: 0.36, alpha: 1),
                                NSColor(red: 0.13, green: 0.10, blue: 0.24, alpha: 1)])?.draw(in: rect, angle: -70)
            NSColor(red: 1, green: 0.86, blue: 0.55, alpha: 0.95).setFill()
            NSBezierPath(ovalIn: NSRect(x: 168, y: 150, width: 84, height: 84)).fill()
            NSColor(red: 0.09, green: 0.07, blue: 0.16, alpha: 0.85).setFill()
            let hills = NSBezierPath()
            hills.move(to: .zero)
            hills.curve(to: NSPoint(x: 300, y: 70), controlPoint1: NSPoint(x: 90, y: 130), controlPoint2: NSPoint(x: 190, y: 20))
            hills.line(to: NSPoint(x: 300, y: 0))
            hills.close()
            hills.fill()
            return true
        }
    }

    // MARK: Render

    private static func shot(_ out: URL, _ name: String, look: Look, dark: Bool, tab: Tab) {
        UserDefaults.standard.set(look.rawValue, forKey: "look")
        let m = makeModel()
        m.tab = tab
        m.isOpen = true
        m.reveal = true
        let p = Palette.make(look, dark: dark)
        let size = m.bodySize(p, NotchContent.from(m.media))
        save(scene(m, dark: dark, height: size.height + 56), to: out.appendingPathComponent("\(name).jpg"))
    }

    private static func closed(_ out: URL, _ name: String, look: Look, notice: NotchNotice.Kind?) {
        UserDefaults.standard.set(look.rawValue, forKey: "look")
        let m = makeModel()
        if let notice { m.show(notice) }
        save(scene(m, dark: true, height: 96, width: 640), to: out.appendingPathComponent("\(name).jpg"))
    }

    private static func scene(_ m: NotchModel, dark: Bool, height: CGFloat, width: CGFloat = 960) -> some View {
        ZStack(alignment: .top) {
            Backdrop(dark: dark)
            NotchRootView(model: m, media: m.media, stats: m.stats, lyrics: m.media.lyrics, sessions: m.sessions)
                .frame(width: width, height: height, alignment: .top)
        }
        .frame(width: width, height: height)
        .environment(\.colorScheme, dark ? .dark : .light)
    }

    private static func save(_ view: some View, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let cg = renderer.cgImage else { print("✗ gagal: \(url.lastPathComponent)"); return }
        let rep = NSBitmapImageRep(cgImage: cg)
        try? rep.representation(using: .jpeg, properties: [.compressionFactor: 0.88])?.write(to: url)
        print("  \(url.lastPathComponent)")
    }
}

/// Latar ala desktop: wallpaper lembut + menu bar tipis.
private struct Backdrop: View {
    var dark: Bool

    var body: some View {
        ZStack(alignment: .top) {
            if dark {
                LinearGradient(colors: [Color(hex: 0x23262B), Color(hex: 0x15171A)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(hex: 0xC8693A, 0.35), .clear], center: .init(x: 0.3, y: 1.1), startRadius: 0, endRadius: 520)
                RadialGradient(colors: [Color(hex: 0x3E6B5C, 0.4), .clear], center: .init(x: 0.85, y: 0.2), startRadius: 0, endRadius: 480)
            } else {
                LinearGradient(colors: [Color(hex: 0xF3EEE6), Color(hex: 0xE6DFD3)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(hex: 0xF1B98C, 0.45), .clear], center: .init(x: 0.3, y: 1.1), startRadius: 0, endRadius: 520)
                RadialGradient(colors: [Color(hex: 0xBFD8C8, 0.55), .clear], center: .init(x: 0.85, y: 0.2), startRadius: 0, endRadius: 480)
            }
            (dark ? Color.black.opacity(0.28) : Color.white.opacity(0.45)).frame(height: 32)
        }
    }
}
#endif
