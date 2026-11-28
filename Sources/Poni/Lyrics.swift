import Foundation

enum LyricsMode: String, CaseIterable, Identifiable {
    case off, panel, both
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: L("Mati", "Off")
        case .panel: L("Di panel", "In panel")
        case .both: L("Panel + notch", "Panel + notch")
        }
    }
    static var current: LyricsMode { LyricsMode(rawValue: UserDefaults.standard.string(forKey: "lyrics") ?? "") ?? .panel }
    static let changed = Notification.Name("PoniLyricsModeChanged")
}

/// Lirik tersinkron dari LRCLIB (lrclib.net, gratis, tanpa akun).
/// Yang dikirim hanya judul, artis, album, dan durasi. Hasilnya disimpan di cache lokal.
final class Lyrics: ObservableObject {
    struct Line: Equatable {
        let time: Double
        let text: String
    }

    @Published private(set) var lines: [Line] = []

    private var key = ""
    private var last: (title: String, artist: String, album: String, duration: Double)?
    private var task: Task<Void, Never>?
    private var misses: Set<String> = []

    var hasSynced: Bool { !lines.isEmpty }

    init() {
        NotificationCenter.default.addObserver(forName: LyricsMode.changed, object: nil, queue: .main) { [weak self] _ in
            guard let self, let l = self.last else { return }
            self.key = ""
            self.load(title: l.title, artist: l.artist, album: l.album, duration: l.duration)
        }
    }

    /// Indeks baris yang sedang dinyanyikan pada detik `t`.
    func index(at t: Double) -> Int? {
        guard let first = lines.first, t + 0.3 >= first.time else { return nil }
        var lo = 0, hi = lines.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if lines[mid].time <= t + 0.3 { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    func load(title: String, artist: String, album: String, duration: Double) {
        let newKey = "\(title)|\(artist)".lowercased()
        // Durasi kadang baru datang di update berikutnya: simpan supaya pencarian ulang memakainya.
        last = (title, artist, album, duration)
        guard newKey != key else { return }
        key = newKey
        task?.cancel()
        lines = []
        guard LyricsMode.current != .off, !title.isEmpty, !misses.contains(newKey) else { return }

        if let cached = Self.readCache(newKey) {
            lines = Self.parse(cached)
            return
        }
        task = Task { [weak self] in
            // Tunggu sebentar: saat skip lagu beruntun, hanya lagu terakhir yang dicari.
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled, let self else { return }
            let info = await MainActor.run { self.last }
            guard let info else { return }
            let lrc = await Self.fetch(title: info.title, artist: info.artist, album: info.album, duration: info.duration)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard self.key == newKey else { return }
                if let lrc, !lrc.isEmpty {
                    Self.writeCache(newKey, lrc)
                    self.lines = Self.parse(lrc)
                } else {
                    self.misses.insert(newKey)
                }
            }
        }
    }

    #if DEBUG
    func preview(_ lines: [Line]) { self.lines = lines }
    #endif

    // MARK: Jaringan

    private struct Record: Decodable {
        let syncedLyrics: String?
        let duration: Double?
    }

    private static func fetch(title: String, artist: String, album: String, duration: Double) async -> String? {
        if duration > 0, !album.isEmpty, !artist.isEmpty,
           let r: Record = await get("https://lrclib.net/api/get", [
               "track_name": title, "artist_name": artist, "album_name": album, "duration": String(Int(duration.rounded()))
           ]), let lrc = r.syncedLyrics, !lrc.isEmpty {
            return lrc
        }
        // Judul dari browser sering berisi "(Official Video)" dan sejenisnya.
        var query = ["track_name": clean(title)]
        if !artist.isEmpty { query["artist_name"] = artist }
        guard let results: [Record] = await get("https://lrclib.net/api/search", query) else { return nil }
        let synced = results.filter { !($0.syncedLyrics ?? "").isEmpty }
        let best = synced.first { duration > 0 && abs(($0.duration ?? 0) - duration) < 4 } ?? synced.first
        return best?.syncedLyrics
    }

    private static func get<T: Decodable>(_ base: String, _ query: [String: String]) async -> T? {
        guard var c = URLComponents(string: base) else { return nil }
        c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = c.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("Poni/0.1 (macOS notch app)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func clean(_ title: String) -> String {
        var t = title
        for pattern in [#"\s*[\(\[][^\)\]]*(official|video|audio|lyric|lirik|mv|visualizer|live|hd|4k)[^\)\]]*[\)\]]"#,
                        #"\s*[|｜].*$"#] {
            t = t.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return t.trimmingCharacters(in: .whitespaces)
    }

    // MARK: LRC

    static func parse(_ lrc: String) -> [Line] {
        let tag = try? NSRegularExpression(pattern: #"\[(\d+):(\d+(?:\.\d+)?)\]"#)
        var out: [Line] = []
        for raw in lrc.split(whereSeparator: \.isNewline) {
            let line = String(raw)
            let ns = line as NSString
            guard let matches = tag?.matches(in: line, range: NSRange(location: 0, length: ns.length)),
                  let lastMatch = matches.last else { continue }
            let text = ns.substring(from: lastMatch.range.location + lastMatch.range.length)
                .trimmingCharacters(in: .whitespaces)
            for m in matches {
                let minutes = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: m.range(at: 2))) ?? 0
                out.append(Line(time: minutes * 60 + seconds, text: text.isEmpty ? "♪" : text))
            }
        }
        return out.sorted { $0.time < $1.time }
    }

    // MARK: Cache

    private static let cacheDir: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("app.poni.Poni/lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// Hash FNV-1a: stabil antar peluncuran (beda dengan `hashValue`).
    private static func file(_ key: String) -> URL {
        var h: UInt64 = 0xcbf29ce484222325
        for byte in key.utf8 { h = (h ^ UInt64(byte)) &* 0x100000001b3 }
        return cacheDir.appendingPathComponent(String(h, radix: 16) + ".lrc")
    }

    private static func readCache(_ key: String) -> String? { try? String(contentsOf: file(key), encoding: .utf8) }
    private static func writeCache(_ key: String, _ lrc: String) { try? lrc.write(to: file(key), atomically: true, encoding: .utf8) }
}

#if DEBUG
/// Cek cepat parser: `swift run -c debug Poni --selftest`.
enum LyricsSelfTest {
    static func run() {
        let lines = Lyrics.parse("[00:01.50]Halo\n[00:03.00][00:10.00]Ulang\n[00:05.20]\nbukan lirik")
        assert(lines.count == 4)
        assert(lines[0] == .init(time: 1.5, text: "Halo"))
        assert(lines[2] == .init(time: 5.2, text: "♪"))
        assert(lines[3].text == "Ulang" && lines[3].time == 10)
        assert(Lyrics.clean("WILDFLOWER (Official Music Video)") == "WILDFLOWER")
        assert(Lyrics.clean("Another Love [Lyric Video] | Tom Odell") == "Another Love")
        assert(ProjectLauncher.commonSuffix(["e-surat-acme-corp", "lppm-acme-corp", "siku-acme-corp"]) == "-acme-corp")
        assert(ProjectLauncher.commonSuffix(["blog", "shop-api", "poni"]) == nil)
        assert(ProjectLauncher.commonSuffix(["app-x", "web-x"]) == nil) // terlalu pendek, tidak dipotong
        assert(ProjectLauncher.commonSuffix(["solo-project"]) == nil)
        print("LyricsSelfTest OK")
    }
}
#endif
