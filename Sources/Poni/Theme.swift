import AppKit
import SwiftUI

extension Color {
    init(hex: UInt32, _ alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum Look: String, CaseIterable, Identifiable {
    case onyx, glass, poni
    var id: String { rawValue }
    var title: String {
        switch self {
        case .onyx: "Onyx"
        case .glass: "Glass"
        case .poni: "Poni"
        }
    }
    static var current: Look { Look(rawValue: UserDefaults.standard.string(forKey: "look") ?? "") ?? .onyx }
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: L("Ikuti sistem", "System")
        case .light: L("Terang", "Light")
        case .dark: L("Gelap", "Dark")
        }
    }
    static var current: Appearance { Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .system }

    static func apply(_ value: Appearance = .current) {
        switch value {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    static var isDark: Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
}

enum Surface {
    case solid(Color)
    case glass(tint: Color, tintBottom: Color)
}

/// Warna & ukuran per gaya, diambil dari desain Poni (Onyx, Glass, Poni × terang/gelap).
struct Palette {
    var surface: Surface = .solid(.black)
    var fg = Color(hex: 0xF5F5F7)
    var fg2 = Color(hex: 0xEBEBF5, 0.62)
    var card = Color.white.opacity(0.07)
    var track = Color.white.opacity(0.18)
    var fill = Color(hex: 0xF5F5F7)
    var knob = Color.white
    var accent = Color(hex: 0xF5F5F7)
    var accentText = Color(hex: 0xF5F5F7)
    var playBg = Color.white.opacity(0.12)
    var playFg = Color.white
    var seg = Color.white.opacity(0.08)
    var segOn = Color.white.opacity(0.24)
    var segOnFg = Color.white
    var segOffFg = Color(hex: 0xEBEBF5, 0.7)
    var hover = Color.white.opacity(0.07)
    var divider = Color.white.opacity(0.08)
    var switchOn = Color(hex: 0x30D158)
    var tabOnBg = Color.white.opacity(0.17)
    var tabOnFg = Color.white
    var limeViz = false

    var radius: CGFloat = 26
    var coverRadius: CGFloat = 16
    var bodyInset = EdgeInsets()
    var bodyBg: Color? = nil
    var bodyRadius: CGFloat = 0
    var innerPad = EdgeInsets(top: 10, leading: 16, bottom: 16, trailing: 16)
    var fringe = false
    /// Jam besar di tab Kalender: tiap gaya punya karakter sendiri.
    var clockFont = Font.system(size: 60, weight: .bold).width(.compressed)
    var clockTracking: CGFloat = -0.5
    /// Warna menit; nil = sama dengan jam.
    var clockMinutes: Color? = nil
    var openSpring = Animation.spring(duration: 0.64, bounce: 0.18)
    /// Pindah tab: lebih cepat dan nyaris tanpa pantulan, supaya terasa responsif.
    var tabSpring = Animation.spring(duration: 0.34, bounce: 0.08)

    /// Tinggi ekstra di bawah strip notch: inset body + padding dalam.
    var extra: CGFloat { bodyInset.top + bodyInset.bottom + innerPad.top + innerPad.bottom }

    static let closeSpring = Animation.spring(duration: 0.44, bounce: 0)

    static func make(_ look: Look, dark: Bool) -> Palette {
        var p = dark ? Palette() : light()
        switch look {
        case .onyx:
            if !dark {
                p.surface = .solid(.black)
                p.bodyInset = EdgeInsets(top: 2, leading: 6, bottom: 6, trailing: 6)
                p.bodyBg = Color(hex: 0xF2F2F5)
                p.bodyRadius = 22
                p.innerPad = EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
                p.coverRadius = 14
            }
        case .glass:
            p.clockFont = .system(size: 52, weight: .thin).width(.expanded)
            p.clockTracking = -1
            p.innerPad = EdgeInsets(top: 42, leading: 16, bottom: 16, trailing: 16)
            if dark {
                p.surface = .glass(tint: Color(hex: 0x1A1A1E, 0.74), tintBottom: Color(hex: 0x1A1A1E, 0.6))
                p.card = Color.white.opacity(0.09)
                p.accent = Color(hex: 0x0A84FF)
                p.accentText = Color(hex: 0x4DA3FF)
                p.playBg = Color.white.opacity(0.16)
            } else {
                p.surface = .glass(tint: Color(hex: 0xFAFAFC, 0.82), tintBottom: Color(hex: 0xFAFAFC, 0.7))
                p.fg2 = Color(hex: 0x1D1D1F, 0.64)
                p.card = Color.white.opacity(0.62)
                p.accent = Color(hex: 0x007AFF)
                p.accentText = Color(hex: 0x0062CC)
                p.playBg = Color.black.opacity(0.08)
                p.playFg = Color(hex: 0x1D1D1F)
                p.segOn = Color.white.opacity(0.95)
            }
        case .poni:
            let lime = Color(hex: 0xD7F25C)
            if dark {
                let ink = Color(hex: 0xF4F1EA)
                p.surface = .solid(Color(hex: 0x1F1E1B))
                p.fg = ink
                p.fg2 = ink.opacity(0.62)
                p.card = ink.opacity(0.07)
                p.track = ink.opacity(0.16)
                p.fill = lime
                p.knob = lime
                p.accent = lime
                p.accentText = lime
                p.seg = ink.opacity(0.08)
                p.segOn = lime
                p.segOnFg = Color(hex: 0x151513)
                p.segOffFg = ink.opacity(0.7)
                p.playBg = lime
                p.playFg = Color(hex: 0x151513)
                p.divider = ink.opacity(0.08)
            } else {
                let ink = Color(hex: 0x1A1916)
                p.surface = .solid(Color(hex: 0xF3EFE6))
                p.fg = ink
                p.fg2 = Color(hex: 0x6B665C)
                p.card = .white
                p.track = ink.opacity(0.12)
                p.fill = ink
                p.knob = lime
                p.accent = ink
                p.accentText = Color(hex: 0x4A6200)
                p.seg = ink.opacity(0.06)
                p.segOn = ink
                p.segOnFg = Color(hex: 0xF3EFE6)
                p.segOffFg = Color(hex: 0x5E594F)
                p.playBg = ink
                p.playFg = lime
                p.divider = ink.opacity(0.08)
            }
            p.clockFont = .system(size: 56, weight: .heavy, design: .rounded)
            p.clockTracking = -1.5
            p.clockMinutes = dark ? lime : Color(hex: 0x4A6200)
            p.switchOn = lime
            p.tabOnBg = lime
            p.tabOnFg = Color(hex: 0x151513)
            p.limeViz = true
            p.radius = 32
            p.coverRadius = 22
            p.innerPad = EdgeInsets(top: 24, leading: 16, bottom: 18, trailing: 16)
            p.fringe = true
            p.openSpring = .spring(duration: 0.82, bounce: 0.32)
            p.tabSpring = .spring(duration: 0.4, bounce: 0.16)
        }
        return p
    }

    private static func light() -> Palette {
        var p = Palette()
        p.fg = Color(hex: 0x1D1D1F)
        p.fg2 = Color(hex: 0x6E6E73)
        p.card = .white
        p.track = Color.black.opacity(0.12)
        p.fill = Color(hex: 0x1D1D1F)
        p.knob = Color(hex: 0x1D1D1F)
        p.accent = Color(hex: 0x1D1D1F)
        p.accentText = Color(hex: 0x1D1D1F)
        p.playBg = Color(hex: 0x1D1D1F)
        p.playFg = .white
        p.seg = Color.black.opacity(0.06)
        p.segOn = .white
        p.segOnFg = Color(hex: 0x1D1D1F)
        p.segOffFg = Color(hex: 0x55555A)
        p.hover = Color.black.opacity(0.045)
        p.divider = Color.black.opacity(0.07)
        p.switchOn = Color(hex: 0x28A745)
        return p
    }
}
