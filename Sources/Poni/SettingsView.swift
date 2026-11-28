import ServiceManagement
import SwiftUI

struct SettingsView: View {
    var p: Palette
    var clipboard: ClipboardStore

    @AppStorage("look") private var lookRaw = Look.onyx.rawValue
    @AppStorage("appearance") private var appearanceRaw = Appearance.system.rawValue
    @AppStorage("lyrics") private var lyricsRaw = LyricsMode.panel.rawValue
    @AppStorage("clipLimit") private var clipLimit = 50
    @AppStorage("language") private var languageRaw = Language.system.rawValue
    @AppStorage(NoticeSetting.charge.rawValue) private var notifCharge = true
    @AppStorage(NoticeSetting.hud.rawValue) private var notifHUD = true
    @AppStorage(NoticeSetting.bluetooth.rawValue) private var notifBT = true
    @AppStorage(NoticeSetting.claude.rawValue) private var notifClaude = true
    @State private var loginEnabled = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            row(L("Gaya", "Style")) {
                HStack(spacing: 8) {
                    ForEach(Look.allCases) { look in
                        lookChip(look)
                    }
                }
            }

            row(L("Bahasa", "Language")) {
                segmented(Language.allCases.map { ($0.rawValue, $0.title) }, selection: languageRaw) { languageRaw = $0 }
            }

            row(L("Tema", "Theme")) {
                segmented(Appearance.allCases.map { ($0.rawValue, $0.title) }, selection: appearanceRaw) { value in
                    appearanceRaw = value
                    Appearance.apply(Appearance(rawValue: value) ?? .system)
                }
            }

            row(L("Lirik", "Lyrics")) {
                segmented(LyricsMode.allCases.map { ($0.rawValue, $0.title) }, selection: lyricsRaw) { value in
                    lyricsRaw = value
                    NotificationCenter.default.post(name: LyricsMode.changed, object: nil)
                }
            }

            row("Clipboard") {
                segmented(["25", "50", "100"].map { ($0, L("\($0) item", "\($0) items")) }, selection: String(clipLimit)) { value in
                    clipLimit = Int(value) ?? 50
                    clipboard.trimToLimit()
                }
            }

            row(L("Notifikasi", "Alerts")) {
                HStack(spacing: 6) {
                    toggleChip("bolt.fill", L("Charger", "Charging"), $notifCharge)
                    toggleChip("speaker.wave.2.fill", L("Volume & kecerahan", "Volume & brightness"), $notifHUD)
                    toggleChip("headphones", "Bluetooth", $notifBT)
                    toggleChip("asterisk", "Claude", $notifClaude)
                }
            }

            Rectangle().fill(p.divider).frame(height: 1)

            HStack {
                PoniSwitch(isOn: Binding(get: { loginEnabled || PreviewMode.active }, set: setLogin), tint: p.switchOn)
                Text(L("Buka otomatis saat login", "Open at login")).font(.system(size: 13))

                Spacer()

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Text(L("Keluar dari Poni", "Quit Poni"))
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(Capsule().fill(p.seg))
                        .foregroundStyle(p.fg2)
                }
                .buttonStyle(PressStyle())
            }
        }
    }

    private func row<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(p.fg2)
                .frame(width: 64, alignment: .leading)
            content()
        }
    }

    private func toggleChip(_ symbol: String, _ title: String, _ value: Binding<Bool>) -> some View {
        let on = value.wrappedValue
        return Button {
            withAnimation(.spring(duration: 0.35, bounce: 0.3)) { value.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: on ? symbol : "minus.circle")
                    .font(.system(size: 11, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                Text(title).font(.system(size: 12, weight: .semibold))
            }
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(Capsule().fill(on ? p.segOn : p.seg))
            .foregroundStyle(on ? p.segOnFg : p.segOffFg)
        }
        .buttonStyle(PressStyle())
    }

    private func lookChip(_ look: Look) -> some View {
        let on = lookRaw == look.rawValue
        return Button {
            withAnimation(.spring(duration: 0.45, bounce: 0.25)) { lookRaw = look.rawValue }
        } label: {
            HStack(spacing: 8) {
                swatch(look)
                Text(look.title).font(.system(size: 13, weight: .semibold))
            }
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(on ? p.segOn : p.seg)
            )
            .foregroundStyle(on ? p.segOnFg : p.segOffFg)
        }
        .buttonStyle(PressStyle())
    }

    @ViewBuilder
    private func swatch(_ look: Look) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        switch look {
        case .onyx:
            shape.fill(Color.black).overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 1))
                .frame(width: 22, height: 22)
        case .glass:
            shape.fill(LinearGradient(colors: [Color(hex: 0xBFD3E6), Color(hex: 0x7E98B3)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 22, height: 22)
        case .poni:
            shape.fill(Color(hex: 0xD7F25C)).frame(width: 22, height: 22)
        }
    }

    private func segmented(_ options: [(String, String)], selection: String,
                           pick: @escaping (String) -> Void) -> some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let on = value == selection
                Button { pick(value) } label: {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background(Capsule().fill(on ? p.segOn : .clear))
                        .foregroundStyle(on ? p.segOnFg : p.segOffFg)
                }
                .buttonStyle(PressStyle())
            }
        }
        .padding(3)
        .background(Capsule().fill(p.seg))
        .animation(.spring(duration: 0.35, bounce: 0.2), value: selection)
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {}
        loginEnabled = SMAppService.mainApp.status == .enabled
    }
}
