import SwiftUI

struct NotchRootView: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var media: NowPlaying
    @ObservedObject var stats: SystemStats
    @ObservedObject var lyrics: Lyrics
    @ObservedObject var sessions: ClaudeSessions
    @AppStorage("look") private var lookRaw = Look.onyx.rawValue
    @AppStorage("lyrics") private var lyricsRaw = LyricsMode.panel.rawValue
    @AppStorage("language") private var languageRaw = Language.system.rawValue
    @Environment(\.colorScheme) private var scheme

    private var look: Look { Look(rawValue: lookRaw) ?? .onyx }
    private var p: Palette { Palette.make(look, dark: scheme == .dark) }
    private var c: NotchContent {
        _ = lyricsRaw
        return NotchContent.from(media)
    }
    private var playing: Bool { c.playing }
    private var live: Bool { model.isLive(c) }

    var body: some View {
        let p = self.p
        let c = self.c
        let size = model.bodySize(p, c)
        let open = model.isOpen
        let notice = open ? nil : model.notice
        let ear: CGFloat = (open || live || notice != nil) ? NotchModel.ear : 0
        let radius: CGFloat = open ? p.radius : (live || notice != nil ? 12 : 9)
        let shape = NotchShape(ear: ear, radius: radius)

        ZStack(alignment: .top) {
            surface(p).opacity(open ? 1 : 0)
            Color.black.opacity(open ? 0 : 1)
            Color.black.frame(height: model.notch.height)

            if p.fringe {
                FringeShape()
                    .fill(Color.black)
                    .frame(height: 10)
                    .padding(.horizontal, ear)
                    .offset(y: model.notch.height - 1 + (open ? 0 : -12))
                    .opacity(open ? 1 : 0)
            }

            if open && model.reveal {
                content(p, width: size.width)
                    .transition(.blurFade())
            }

            wings(p, bodyWidth: size.width)
                .padding(.horizontal, ear)

            if live && c.lyricsLive {
                LiveLyric(media: media, lyrics: lyrics)
                    .frame(width: size.width - 24, height: NotchModel.lyricLineHeight)
                    .padding(.top, model.notch.height - 2)
                    .transition(.blurFade(scale: 0.9, y: -6, radius: 6))
            }
        }
        .frame(width: size.width + 2 * ear, height: size.height, alignment: .top)
        // Ganti bahasa: bangun ulang isinya supaya semua teks ikut berubah.
        .id(languageRaw)
        .clipShape(shape)
        .background(
            shape.fill(Color.black)
                .shadow(color: .black.opacity(open ? (scheme == .dark ? 0.4 : 0.25) : 0), radius: 14, y: 10)
        )
        .animation(open ? p.openSpring : Palette.closeSpring, value: live)
        .modifier(ShelfDrop(model: model, spring: p.tabSpring))
        .animation(p.openSpring, value: c.lyricsLive)
        .animation(p.openSpring, value: c.lyrics)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: Permukaan

    @ViewBuilder
    private func surface(_ p: Palette) -> some View {
        switch p.surface {
        case .solid(let color):
            color
        case .glass(let tint, let tintBottom):
            ZStack(alignment: .top) {
                GlassBackground()
                LinearGradient(colors: [tint, tintBottom], startPoint: .top, endPoint: .bottom)
                EasedFade(solid: model.notch.height, fade: 64)
            }
        }
    }

    // MARK: Konten tab

    private func content(_ p: Palette, width: CGFloat) -> some View {
        let inset = p.bodyInset
        return ZStack(alignment: .top) {
            Group {
                switch model.tab {
                case .media: MediaView(media: media, lyrics: lyrics, p: p, showLyrics: c.lyrics)
                case .calendar: CalendarTabView(calendar: model.calendar, stats: stats, p: p)
                case .shelf: ShelfTabView(shelf: model.shelf, p: p, targeted: model.dropTargeted)
                case .clipboard: ClipboardTabView(clipboard: model.clipboard, p: p)
                case .claude:
                    ClaudeTabView(sessions: model.sessions, ask: model.ask, launcher: model.launcher, mysql: model.mysql,
                                  p: p, onTyping: { model.holdOpen = $0 })
                case .settings: SettingsView(p: p, clipboard: model.clipboard)
                }
            }
            .id(model.tab)
            .transition(.tabSwitch)
            .frame(height: model.contentHeight(c), alignment: .top)
        }
        .padding(p.innerPad)
        .frame(width: width - inset.leading - inset.trailing, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: p.bodyRadius, style: .continuous).fill(p.bodyBg ?? .clear)
        )
        .foregroundStyle(p.fg)
        .padding(.top, model.notch.height + inset.top)
    }

    // MARK: Sayap kiri-kanan notch

    private func wings(_ p: Palette, bodyWidth: CGFloat) -> some View {
        let side = max(0, (bodyWidth - model.notch.width) / 2)
        let open = model.isOpen
        return HStack(spacing: 0) {
            ZStack(alignment: .trailing) {
                if open {
                    tabBar(p)
                        .padding(.trailing, 8)
                        .transition(.blurFade(scale: 0.92, y: 0, radius: 4))
                } else if model.notice != nil {
                    EmptyView()
                } else if live {
                    Cover(image: media.artwork, tint: media.tint, radius: 6)
                        .frame(width: 21, height: 21)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 9)
                        .transition(.blurFade(scale: 0.6, y: 0, radius: 4))
                }
            }
            .frame(width: side, alignment: .trailing)
            .overlay(alignment: .leading) {
                if let notice = model.notice, !open {
                    NoticeLeft(notice: notice, p: p)
                        .padding(.leading, 12)
                        .id(notice.kindKey)
                        .transition(.blurFade(scale: 0.7, y: 0, radius: 5))
                }
            }

            Spacer().frame(width: model.notch.width)

            ZStack(alignment: .leading) {
                if open {
                    status
                        .padding(.leading, 10)
                        .transition(.blurFade(scale: 0.92, y: 0, radius: 4))
                } else if model.notice != nil {
                    EmptyView()
                } else if live {
                    Visualizer(playing: playing, color: p.limeViz ? Color(hex: 0xD7F25C) : media.tint,
                               bars: 5, barWidth: 2.8, spacing: 2.2, height: 14)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 11)
                        .transition(.blurFade(scale: 0.6, y: 0, radius: 4))
                }
            }
            .frame(width: side, alignment: .leading)
            .overlay(alignment: .trailing) {
                if let notice = model.notice, !open {
                    NoticeRight(notice: notice, p: p)
                        .padding(.trailing, 12)
                        .id(notice.kindKey)
                        .transition(.blurFade(scale: 0.7, y: 0, radius: 5))
                }
            }
        }
        .frame(height: model.notch.height)
        .clipped()
    }

    private func tabBar(_ p: Palette) -> some View {
        HStack(spacing: 2) {
            ForEach(Tab.allCases) { tab in
                let on = model.tab == tab
                Button {
                    withAnimation(p.tabSpring) { model.tab = tab }
                } label: {
                    HStack(spacing: on ? 6 : 0) {
                        Image(systemName: tab.symbol).font(.system(size: 12, weight: .semibold))
                            .overlay(alignment: .topTrailing) {
                                if tab == .claude && sessions.needsAttention && !on {
                                    Circle().fill(Color(hex: 0xFF9F0A)).frame(width: 6, height: 6).offset(x: 3, y: -2)
                                }
                            }
                        if on {
                            Text(tab.title)
                                .font(.system(size: 12, weight: .semibold))
                                .fixedSize()
                                .transition(.blurFade(scale: 0.8, y: 0, radius: 3))
                        }
                    }
                    .padding(.horizontal, 7)
                    .frame(height: 24)
                    .background(Capsule().fill(on ? p.tabOnBg : .clear))
                    .foregroundStyle(on ? p.tabOnFg : Color.white.opacity(0.62))
                }
                .buttonStyle(PressStyle())
                .help(tab.title)
            }
        }
    }

    private var status: some View {
        let level = stats.ramFraction >= 0.9 ? 2 : (stats.ramFraction >= 0.75 ? 1 : 0)
        let ramColor = [Color.white.opacity(0.86), Color(hex: 0xFFB340), Color(hex: 0xFF6961)][level]
        return HStack(spacing: 12) {
            HStack(spacing: 5) {
                Image(systemName: "memorychip").font(.system(size: 11, weight: .semibold))
                Text(String(format: "%.1f GB", stats.ramUsed).decimalForLanguage)
            }
            .foregroundStyle(ramColor)
            .help(L("Pemakaian RAM", "Memory used"))

            HStack(spacing: 5) {
                Text("\(stats.battery)%")
                Image(systemName: stats.charging ? "battery.100percent.bolt" : batterySymbol)
                    .font(.system(size: 13))
                    .foregroundStyle(stats.charging ? Color(hex: 0x30D158) : .white.opacity(0.86))
            }
            .foregroundStyle(.white.opacity(0.86))
            .help(L("Baterai", "Battery"))
        }
        .font(.system(size: 12, weight: .semibold).monospacedDigit())
    }

    private var batterySymbol: String {
        switch stats.battery {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}

/// Seret file ke notch → masuk Shelf. Dilewati saat render preview (onDrop tidak tergambar ImageRenderer).
private struct ShelfDrop: ViewModifier {
    @ObservedObject var model: NotchModel
    var spring: Animation

    func body(content: Content) -> some View {
        if PreviewMode.active {
            content
        } else {
            content.onDrop(of: [.fileURL], isTargeted: Binding(get: { model.dropTargeted }, set: { on in
                model.dropTargeted = on
                if on && model.tab != .shelf { withAnimation(spring) { model.tab = .shelf } }
            })) { providers in
                ShelfStore.load(providers, into: model.shelf)
                return true
            }
        }
    }
}
