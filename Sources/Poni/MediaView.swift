import SwiftUI

struct MediaView: View {
    @ObservedObject var media: NowPlaying
    @ObservedObject var lyrics: Lyrics
    var p: Palette
    var showLyrics: Bool

    @State private var scrub: Double?
    @Environment(\.colorScheme) private var scheme

    private var vizColor: Color {
        if p.limeViz { return scheme == .dark ? Color(hex: 0xD7F25C) : Color(hex: 0x4A6200) }
        return scheme == .dark ? media.tint : media.tintLight
    }

    var body: some View {
        if media.hasMedia {
            player
        } else {
            empty
        }
    }

    private var player: some View {
        VStack(spacing: 10) {
            playerRow
            if showLyrics {
                LyricLines(media: media, lyrics: lyrics, p: p)
                    .frame(height: 40)
                    .transition(.blurFade(scale: 0.96, y: -6, radius: 6))
            }
        }
    }

    private var playerRow: some View {
        HStack(spacing: 16) {
            Cover(image: media.artwork, tint: media.tint, radius: p.coverRadius)
                .frame(width: 140, height: 140)
                .shadow(color: .black.opacity(0.28), radius: 14, y: 10)
                .id(media.title)
                .transition(.blurFade(scale: 0.94, y: 0, radius: 8))

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    HStack(spacing: 6) {
                        Circle().fill(media.sourceColor).frame(width: 7, height: 7)
                        Text(media.sourceName).font(.system(size: 11, weight: .medium)).lineLimit(1)
                    }
                    .padding(.leading, 8)
                    .padding(.trailing, 9)
                    .frame(height: 22)
                    .background(Capsule().fill(p.card))
                    .foregroundStyle(p.fg2)

                    Spacer()

                    if media.isPlaying {
                        Visualizer(playing: true, color: vizColor,
                                   bars: 5, barWidth: 2.6, spacing: 2.4, height: 16)
                            .transition(.blurFade(scale: 0.7, y: 0, radius: 3))
                    } else {
                        Text(L("Dijeda", "Paused"))
                            .font(.system(size: 11))
                            .foregroundStyle(p.fg2)
                            .transition(.blurFade(scale: 0.9, y: 0, radius: 3))
                    }
                }
                .frame(height: 22)
                .animation(.spring(duration: 0.4, bounce: 0.2), value: media.isPlaying)

                Group {
                    Text(media.title)
                        .font(.system(size: 17, weight: .semibold))
                        .tracking(-0.3)
                        .padding(.top, 9)
                    Text(media.artist.isEmpty ? media.album : media.artist)
                        .font(.system(size: 13))
                        .foregroundStyle(p.fg2)
                        .padding(.top, 1)
                }
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(media.title)
                .transition(.blurFade(scale: 1, y: 4, radius: 6))

                Spacer(minLength: 0)
                progress
                controls.padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
        }
        .frame(height: 140)
        .animation(.spring(duration: 0.5, bounce: 0.15), value: media.title)
    }

    private var progress: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let duration = max(media.duration, 0.001)
            let current = scrub ?? media.elapsed(at: context.date)
            let fraction = min(max(current / duration, 0), 1)
            VStack(spacing: 1) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(p.track).frame(height: 4)
                        Capsule().fill(p.fill).frame(width: geo.size.width * fraction, height: 4)
                        Circle()
                            .fill(p.knob)
                            .frame(width: scrub == nil ? 10 : 13, height: scrub == nil ? 10 : 13)
                            .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
                            .offset(x: geo.size.width * fraction - (scrub == nil ? 5 : 6.5))
                            .animation(.spring(duration: 0.25, bounce: 0.4), value: scrub == nil)
                    }
                    .frame(height: 14)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                scrub = min(max(v.location.x / geo.size.width, 0), 1) * duration
                            }
                            .onEnded { v in
                                let target = min(max(v.location.x / geo.size.width, 0), 1) * duration
                                media.seek(to: target)
                                scrub = nil
                            }
                    )
                }
                .frame(height: 14)

                HStack {
                    Text(Self.format(current))
                    Spacer()
                    Text("−" + Self.format(max(duration - current, 0)))
                }
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(p.fg2)
            }
            .opacity(media.duration > 0 ? 1 : 0.4)
        }
    }

    private var controls: some View {
        HStack(spacing: 22) {
            Button { media.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 17)).frame(width: 34, height: 34)
            }
            .help(L("Sebelumnya", "Previous"))

            Button { media.togglePlay() } label: {
                ZStack {
                    Circle().fill(p.playBg)
                    Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(p.playFg)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 36, height: 36)
            }
            .help(media.isPlaying ? L("Jeda", "Pause") : L("Putar", "Play"))

            Button { media.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 17)).frame(width: 34, height: 34)
            }
            .help(L("Berikutnya", "Next"))
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(p.fg)
        .frame(maxWidth: .infinity)
    }

    private var empty: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: p.coverRadius, style: .continuous).fill(p.card)
                Image(systemName: "music.note")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(p.fg2)
            }
            .frame(width: 140, height: 140)

            VStack(alignment: .leading, spacing: 4) {
                Text(L("Tidak ada yang diputar", "Nothing playing"))
                    .font(.system(size: 17, weight: .semibold))
                Text(L("Putar lagu di Spotify atau video di browser, nanti muncul di sini.", "Play a song in Spotify or a video in your browser and it shows up here."))
                    .font(.system(size: 13))
                    .foregroundStyle(p.fg2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    static func format(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.down))
        if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) }
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Dua baris lirik ala karaoke: baris yang sedang dinyanyikan dan baris berikutnya.
struct LyricLines: View {
    @ObservedObject var media: NowPlaying
    @ObservedObject var lyrics: Lyrics
    var p: Palette

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { context in
            let i = lyrics.index(at: media.elapsed(at: context.date))
            let current = i.map { lyrics.lines[$0].text } ?? "♪"
            let nextIndex = (i ?? -1) + 1
            let next = nextIndex < lyrics.lines.count ? lyrics.lines[nextIndex].text : ""
            VStack(spacing: 3) {
                ZStack {
                    Text(current)
                        .font(.system(size: 15, weight: .semibold))
                        .tracking(-0.2)
                        .foregroundStyle(p.fg)
                        .id("now-\(i ?? -1)")
                        .transition(.lyricLine)
                }
                .frame(height: 20)
                ZStack {
                    Text(next)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(p.fg2.opacity(0.75))
                        .id("next-\(i ?? -1)")
                        .transition(.lyricLine)
                }
                .frame(height: 16)
            }
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity)
            .animation(.spring(duration: 0.55, bounce: 0.2), value: i)
        }
    }
}

/// Satu baris lirik di bawah notch saat tertutup.
struct LiveLyric: View {
    @ObservedObject var media: NowPlaying
    @ObservedObject var lyrics: Lyrics

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { context in
            let i = lyrics.index(at: media.elapsed(at: context.date))
            Text(i.map { lyrics.lines[$0].text } ?? "♪")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.88))
                .lineLimit(1)
                .truncationMode(.tail)
                .id(i ?? -1)
                .transition(.lyricLine)
                .frame(maxWidth: .infinity)
                .animation(.spring(duration: 0.5, bounce: 0.15), value: i)
        }
    }
}

extension AnyTransition {
    /// Baris baru naik dari bawah, baris lama naik keluar sambil blur.
    static var lyricLine: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurFade(radius: 6, opacity: 0, scale: 1, y: 10),
                                 identity: BlurFade(radius: 0, opacity: 1, scale: 1, y: 0)),
            removal: .modifier(active: BlurFade(radius: 6, opacity: 0, scale: 1, y: -10),
                               identity: BlurFade(radius: 0, opacity: 1, scale: 1, y: 0))
        )
    }
}
