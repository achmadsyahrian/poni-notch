import AppKit
import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case media, calendar, shelf, clipboard, claude, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .media: "Media"
        case .calendar: L("Kalender", "Calendar")
        case .shelf: "Shelf"
        case .clipboard: "Clipboard"
        case .claude: "Claude"
        case .settings: L("Pengaturan", "Settings")
        }
    }

    var symbol: String {
        switch self {
        case .media: "music.note"
        case .calendar: "calendar"
        case .shelf: "tray"
        case .clipboard: "doc.on.clipboard"
        case .claude: "asterisk"
        case .settings: "gearshape"
        }
    }

    var width: CGFloat { self == .claude ? 760 : 700 }
}

/// Apa yang sedang tampil, untuk menghitung ukuran notch.
struct NotchContent {
    var playing = false
    /// Lirik tersinkron tersedia dan mode lirik tidak mati.
    var lyrics = false
    /// Baris lirik ditampilkan di bawah notch saat tertutup.
    var lyricsLive = false

    static func from(_ media: NowPlaying) -> NotchContent {
        let mode = LyricsMode.current
        let playing = media.hasMedia && media.isPlaying
        let synced = media.lyrics.hasSynced
        return NotchContent(playing: playing,
                            lyrics: synced && mode != .off,
                            lyricsLive: synced && mode == .both && playing)
    }
}

/// Keadaan notch. Ukurannya dihitung di sini supaya tampilan dan deteksi hover memakai angka yang sama.
final class NotchModel: ObservableObject {
    @Published var isOpen = false
    @Published var reveal = false
    @Published var tab: Tab = .media
    @Published var notch = CGSize(width: 185, height: 32)
    @Published var dropTargeted = false
    @Published private(set) var notice: NotchNotice?
    private var noticeWork: DispatchWorkItem?

    let media = NowPlaying()
    let stats = SystemStats()
    let calendar = CalendarStore()
    let shelf = ShelfStore()
    let clipboard = ClipboardStore()
    let sessions = ClaudeSessions()
    let ask = QuickAsk()
    let launcher = ProjectLauncher()
    let mysql = MySQLControl()

    /// Panel tetap terbuka selama kolom ketik aktif, walau mouse keluar.
    @Published var holdOpen = false

    static let wing: CGFloat = 58
    static let lyricWing: CGFloat = 90
    static let lyricLineHeight: CGFloat = 24
    static let ear: CGFloat = 10

    func isLive(_ c: NotchContent) -> Bool { c.playing && !isOpen && notice == nil }

    /// Munculkan notifikasi ±2,4 detik. Tidak muncul kalau panel sedang terbuka.
    func show(_ kind: NotchNotice.Kind) {
        guard !isOpen else { return }
        noticeWork?.cancel()
        let p = palette
        // Notifikasi berturut-turut (mis. volume digeser) cukup memperbarui isi, tanpa animasi ulang.
        if notice != nil, case .volume = kind, case .volume = notice!.kind {
            notice = NotchNotice(kind: kind)
        } else if notice != nil, case .brightness = kind, case .brightness = notice!.kind {
            notice = NotchNotice(kind: kind)
        } else {
            withAnimation(p.openSpring) { notice = NotchNotice(kind: kind) }
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(Palette.closeSpring) { self?.notice = nil }
        }
        noticeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
    }

    func dismissNotice() {
        noticeWork?.cancel()
        notice = nil
    }

    func contentHeight(_ c: NotchContent) -> CGFloat {
        switch tab {
        case .media: 140 + (c.lyrics ? 50 : 0)
        case .calendar: 164
        case .shelf: 124
        case .clipboard: 218
        case .claude: 300
        case .settings: 312
        }
    }

    func bodySize(_ p: Palette, _ c: NotchContent) -> CGSize {
        if isOpen {
            return CGSize(width: tab.width, height: notch.height + p.extra + contentHeight(c))
        }
        if let notice {
            return CGSize(width: notch.width + 2 * notice.wing, height: notch.height)
        }
        if c.lyricsLive {
            return CGSize(width: notch.width + 2 * Self.lyricWing, height: notch.height + Self.lyricLineHeight)
        }
        if c.playing {
            return CGSize(width: notch.width + 2 * Self.wing, height: notch.height)
        }
        return notch
    }

    var palette: Palette { Palette.make(Look.current, dark: Appearance.isDark) }
}
