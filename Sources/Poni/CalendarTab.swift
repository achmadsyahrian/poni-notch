import AppKit
import EventKit
import SwiftUI

/// Acara hari ini dari aplikasi Kalender (termasuk akun Google yang tersambung di macOS).
final class CalendarStore: ObservableObject {
    struct Item: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let allDay: Bool
        let location: String?
        let color: Color
    }

    enum Access { case unknown, granted, denied }

    @Published private(set) var access: Access = .unknown
    @Published private(set) var items: [Item] = []

    private let store = EKEventStore()

    init() {
        updateAccess()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.refresh()
        }
    }

    private func updateAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess, .authorized: access = .granted
        case .notDetermined: access = .unknown
        default: access = .denied
        }
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.updateAccess()
                self?.refresh()
            }
        }
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    #if DEBUG
    func preview(_ items: [Item]) {
        access = .granted
        self.items = items
    }
    #endif

    func refresh() {
        #if DEBUG
        if PreviewMode.active { return }
        #endif
        updateAccess()
        guard access == .granted else { items = []; return }
        let now = Date()
        let endOfDay = Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: now) ?? now
        let predicate = store.predicateForEvents(withStart: Calendar.current.startOfDay(for: now), end: endOfDay, calendars: nil)
        items = store.events(matching: predicate)
            .filter { $0.endDate > now }
            .sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
            .prefix(3)
            .map { e in
                Item(id: e.eventIdentifier ?? UUID().uuidString,
                     title: e.title ?? L("(Tanpa judul)", "(No title)"),
                     start: e.startDate, end: e.endDate, allDay: e.isAllDay,
                     location: e.location?.isEmpty == false ? e.location : nil,
                     color: Color(nsColor: e.calendar.color ?? .systemBlue))
            }
    }
}

struct CalendarTabView: View {
    @ObservedObject var calendar: CalendarStore
    @ObservedObject var stats: SystemStats
    var p: Palette


    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            clock.frame(width: 220, alignment: .leading)
            Rectangle().fill(p.divider).frame(width: 1)
            events.frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .onAppear { calendar.refresh() }
    }

    private var clock: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: 0) {
                (Text(Self.format(context.date, "HH"))
                    + Text(":").foregroundColor(p.fg2)
                    + Text(Self.format(context.date, "mm")).foregroundColor(p.clockMinutes ?? p.fg))
                    .font(p.clockFont.monospacedDigit())
                    .tracking(p.clockTracking)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(height: 60, alignment: .leading)
                    .contentTransition(.numericText())
                    .animation(.spring(duration: 0.5), value: context.date)
                Text(Self.format(context.date, Language.isIndonesian ? "EEEE, d MMMM yyyy" : "EEEE, MMMM d, yyyy"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(p.fg2)
                    .padding(.top, 4)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 7) {
                    meter("memorychip", "RAM", value: stats.ramFraction,
                          text: String(format: "%.1f/%.0f GB", stats.ramUsed, stats.ramTotal).decimalForLanguage,
                          color: stats.ramFraction >= 0.9 ? Color(hex: 0xFF453A) : (stats.ramFraction >= 0.75 ? Color(hex: 0xFF9F0A) : p.fill))
                    meter(stats.charging ? "bolt.fill" : "battery.75percent", stats.charging ? L("Mengisi", "Charging") : L("Baterai", "Battery"),
                          value: Double(stats.battery) / 100, text: "\(stats.battery)%",
                          color: stats.charging ? Color(hex: 0x30D158) : p.fill)
                }
            }
        }
    }

    private func meter(_ symbol: String, _ label: String, value: Double, text: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).frame(width: 14)
            Text(label).font(.system(size: 11, weight: .medium)).lineLimit(1).frame(width: 60, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(p.track)
                    Capsule().fill(color).frame(width: geo.size.width * min(max(value, 0), 1))
                }
            }
            .frame(height: 4)
            Text(text).font(.system(size: 11, weight: .semibold).monospacedDigit()).frame(width: 56, alignment: .trailing)
        }
        .foregroundStyle(p.fg2)
        .animation(.spring(duration: 0.6), value: value)
    }

    @ViewBuilder
    private var events: some View {
        switch calendar.access {
        case .unknown, .denied:
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "calendar.badge.exclamationmark").font(.system(size: 22)).foregroundStyle(p.fg2)
                Text(L("Poni belum bisa membaca Kalender", "Poni can't read your Calendar yet")).font(.system(size: 14, weight: .semibold))
                Text(L("Acara hari ini dari aplikasi Kalender akan muncul di sini.", "Today's events from the Calendar app will show up here."))
                    .font(.system(size: 12)).foregroundStyle(p.fg2)
                Button {
                    calendar.access == .unknown ? calendar.requestAccess() : calendar.openPrivacySettings()
                } label: {
                    Text(calendar.access == .unknown ? L("Izinkan akses", "Allow access") : L("Buka Pengaturan Privasi", "Open Privacy Settings"))
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12).frame(height: 28)
                        .background(Capsule().fill(p.segOn))
                        .foregroundStyle(p.segOnFg)
                }
                .buttonStyle(PressStyle())
            }
        case .granted:
            if calendar.items.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "checkmark.circle").font(.system(size: 22)).foregroundStyle(p.fg2)
                    Text(L("Tidak ada acara lagi hari ini", "No more events today")).font(.system(size: 14, weight: .semibold))
                    Text(L("Waktunya fokus, atau istirahat.", "Time to focus, or take a break.")).font(.system(size: 12)).foregroundStyle(p.fg2)
                }
                .padding(.top, 8)
            } else {
                VStack(spacing: 4) {
                    ForEach(Array(calendar.items.enumerated()), id: \.element.id) { index, item in
                        eventRow(item, highlight: index == 0)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func eventRow(_ item: CalendarStore.Item, highlight: Bool) -> some View {
        let now = Date()
        let ongoing = !item.allDay && item.start <= now
        let tag = ongoing ? L("Sedang berlangsung", "Happening now") : (highlight ? L("Berikutnya", "Up next") : nil)
        return HStack(spacing: 10) {
            Capsule().fill(item.color).frame(width: 3.5, height: 34)
            Text(item.allDay ? L("Seharian", "All day") : Self.format(item.start, L("HH.mm", "HH:mm")))
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .frame(width: 58, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(subtitle(item)).font(.system(size: 11)).foregroundStyle(p.fg2).lineLimit(1)
            }
            Spacer(minLength: 4)
            if let tag {
                Text(tag).font(.system(size: 11, weight: .semibold)).foregroundStyle(p.accentText)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(highlight ? p.card : .clear))
    }

    private func subtitle(_ item: CalendarStore.Item) -> String {
        var parts: [String] = []
        if let loc = item.location { parts.append(loc) }
        if !item.allDay {
            let minutes = Int(item.end.timeIntervalSince(item.start) / 60)
            parts.append(minutes >= 60 && minutes % 60 == 0 ? L("\(minutes / 60) jam", "\(minutes / 60) hr") : (minutes >= 60 ? L("\(minutes / 60) j \(minutes % 60) mnt", "\(minutes / 60) hr \(minutes % 60) min") : L("\(minutes) mnt", "\(minutes) min")))
        }
        return parts.joined(separator: " · ")
    }

    static func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Language.locale
        f.dateFormat = pattern
        return f.string(from: date)
    }
}
