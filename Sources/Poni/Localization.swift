import Foundation

/// Bahasa tampilan. "Ikuti sistem" memakai bahasa Indonesia kalau macOS berbahasa Indonesia, selain itu Inggris.
enum Language: String, CaseIterable, Identifiable {
    case system, en, id
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: L("Ikuti sistem", "System")
        case .en: "English"
        case .id: "Indonesia"
        }
    }

    static var current: Language { Language(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .system }

    static var isIndonesian: Bool {
        switch current {
        case .id: true
        case .en: false
        case .system: Locale.preferredLanguages.first?.lowercased().hasPrefix("id") ?? false
        }
    }

    static var locale: Locale { Locale(identifier: isIndonesian ? "id_ID" : "en_US") }
}

/// Teks UI dalam dua bahasa: `L("Pengaturan", "Settings")`.
func L(_ indonesian: String, _ english: String) -> String {
    Language.isIndonesian ? indonesian : english
}

extension String {
    /// "5.1" → "5,1" untuk bahasa Indonesia.
    var decimalForLanguage: String { Language.isIndonesian ? replacingOccurrences(of: ".", with: ",") : self }
}
