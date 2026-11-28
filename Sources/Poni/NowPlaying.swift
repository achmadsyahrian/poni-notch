import AppKit
import SwiftUI

/// Membaca "Now Playing" sistem (Spotify, Music, YouTube di browser, dll.) lewat mediaremote-adapter.
/// Adapter dijalankan dengan /usr/bin/perl karena hanya proses Apple yang boleh membaca MediaRemote sejak macOS 15.4.
final class NowPlaying: ObservableObject {
    @Published private(set) var title = ""
    @Published private(set) var artist = ""
    @Published private(set) var album = ""
    @Published private(set) var isPlaying = false
    @Published private(set) var duration: Double = 0
    @Published private(set) var artwork: NSImage?
    @Published private(set) var tint = NowPlaying.fallbackTint
    /// Versi lebih gelap dari `tint` untuk latar terang.
    @Published private(set) var tintLight = NowPlaying.fallbackTintLight
    @Published private(set) var bundleID: String?

    static let fallbackTint = Color(hex: 0xF4C95D)
    static let fallbackTintLight = Color(hex: 0xB07A12)

    let lyrics = Lyrics()

    private var elapsedAt: Double = 0
    private var timestamp = Date()
    private var rate: Double = 1
    private var state: [String: Any] = [:]
    private var lastArtwork: String?
    private var process: Process?
    private var buffer = Data()

    var hasMedia: Bool { !title.isEmpty }

    func elapsed(at now: Date = Date()) -> Double {
        var value = elapsedAt
        if isPlaying { value += now.timeIntervalSince(timestamp) * rate }
        value = max(value, 0)
        return duration > 0 ? min(value, duration) : value
    }

    // MARK: Sumber

    var sourceName: String {
        guard let id = bundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return "Media" }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    var sourceColor: Color {
        let id = (bundleID ?? "").lowercased()
        if id.contains("spotify") { return Color(hex: 0x1ED760) }
        if id.contains("apple.music") || id.contains("itunes") { return Color(hex: 0xFC3C44) }
        if id.contains("brave") || id.contains("chrome") || id.contains("safari") || id.contains("firefox")
            || id.contains("arc") || id.contains("edge") { return Color(hex: 0xFF453A) }
        return Color(hex: 0x8E8E93)
    }

    // MARK: Proses adapter

    private var resources: (script: String, framework: String)? {
        guard let dir = Bundle.main.resourceURL else { return nil }
        let script = dir.appendingPathComponent("mediaremote-adapter.pl").path
        let framework = dir.appendingPathComponent("MediaRemoteAdapter.framework").path
        guard FileManager.default.fileExists(atPath: script) else { return nil }
        return (script, framework)
    }

    func start() {
        guard process == nil, let res = resources else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [res.script, res.framework, "stream", "--micros", "--debounce=40"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            DispatchQueue.main.async { self?.consume(data) }
        }
        p.terminationHandler = { [weak self] _ in
            pipe.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async {
                self?.process = nil
                // Adapter mati (mis. setelah sleep): hidupkan lagi.
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.start() }
            }
        }
        do {
            try p.run()
            process = p
        } catch {
            process = nil
        }
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = Data(buffer[buffer.startIndex..<newline])
            buffer.removeSubrange(buffer.startIndex...newline)
            guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let payload = object["payload"] as? [String: Any] else { continue }
            if (object["diff"] as? Bool) == true {
                for (key, value) in payload {
                    if value is NSNull { state.removeValue(forKey: key) } else { state[key] = value }
                }
            } else {
                state = payload
            }
            apply()
        }
    }

    private func apply() {
        let s = state
        title = s["title"] as? String ?? ""
        artist = s["artist"] as? String ?? ""
        album = s["album"] as? String ?? ""
        isPlaying = s["playing"] as? Bool ?? false
        duration = (s["durationMicros"] as? Double ?? 0) / 1_000_000
        elapsedAt = (s["elapsedTimeMicros"] as? Double ?? 0) / 1_000_000
        if let ts = s["timestampEpochMicros"] as? Double {
            timestamp = Date(timeIntervalSince1970: ts / 1_000_000)
        } else {
            timestamp = Date()
        }
        let r = s["playbackRate"] as? Double ?? 1
        rate = r > 0 ? r : 1
        bundleID = (s["parentApplicationBundleIdentifier"] as? String) ?? (s["bundleIdentifier"] as? String)

        let art = s["artworkData"] as? String
        if art != lastArtwork {
            lastArtwork = art
            let image = art.flatMap { Data(base64Encoded: $0) }.flatMap(NSImage.init(data:))
            artwork = image
            let tints = image.map(Self.tints(of:)) ?? (Self.fallbackTint, Self.fallbackTintLight)
            tint = tints.0
            tintLight = tints.1
        }
        lyrics.load(title: title, artist: artist, album: album, duration: duration)
    }

    #if DEBUG
    func preview(title: String, artist: String, playing: Bool, duration: Double, elapsed: Double,
                 artwork: NSImage?, tint: Color, bundleID: String) {
        self.title = title
        self.artist = artist
        self.isPlaying = playing
        self.duration = duration
        self.elapsedAt = elapsed
        self.timestamp = Date()
        self.artwork = artwork
        self.tint = tint
        self.tintLight = tint
        self.bundleID = bundleID
    }
    #endif

    // MARK: Kontrol

    func togglePlay() {
        elapsedAt = elapsed()
        timestamp = Date()
        isPlaying.toggle()
        run(["send", "2"])
    }

    func next() { run(["send", "4"]) }
    func previous() { run(["send", "5"]) }

    func seek(to seconds: Double) {
        elapsedAt = seconds
        timestamp = Date()
        run(["seek", String(Int(seconds * 1_000_000))])
    }

    private func run(_ args: [String]) {
        guard let res = resources else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [res.script, res.framework] + args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }

    /// Warna rata-rata sampul: versi cerah (untuk latar gelap) dan versi gelap (untuk latar terang).
    private static func tints(of image: NSImage) -> (Color, Color) {
        let fallback = (fallbackTint, fallbackTintLight)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 4, bitsPerPixel: 32) else {
            return fallback
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: 1, height: 1))
        NSGraphicsContext.restoreGraphicsState()
        guard let c = rep.colorAt(x: 0, y: 0)?.usingColorSpace(.deviceRGB) else { return fallback }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        if s < 0.12 { return (Color(white: 0.92), Color(white: 0.32)) }
        let sat = min(max(s, 0.4), 0.75)
        return (Color(hue: h, saturation: sat, brightness: max(b, 0.85)),
                Color(hue: h, saturation: min(sat + 0.15, 0.9), brightness: 0.52))
    }
}
