import AppKit
import AudioToolbox
import CoreAudio
import IOBluetooth
import IOKit
import IOKit.ps
import SwiftUI

/// Notifikasi singkat yang muncul dari notch.
struct NotchNotice: Equatable {
    enum DeviceKind { case headphones, mouse, keyboard, other }

    enum Kind: Equatable {
        case charge(battery: Int)
        case volume(level: Double, muted: Bool)
        case brightness(level: Double)
        case bluetooth(name: String, device: DeviceKind, connected: Bool, battery: Int?)
        case claude(project: String, needsPermission: Bool)
    }

    let id = UUID()
    let kind: Kind

    /// Lebar tiap sayap di kiri-kanan notch.
    var wing: CGFloat {
        if case .bluetooth(_, _, let connected, let battery) = kind { return battery != nil && connected ? 178 : 143 }
        if case .claude = kind { return 143 }
        return 118
    }

    static func == (a: NotchNotice, b: NotchNotice) -> Bool { a.id == b.id }
}

enum NoticeSetting: String {
    case charge = "notif.charge"
    case hud = "notif.hud"
    case bluetooth = "notif.bt"
    case claude = "notif.claude"

    var enabled: Bool { UserDefaults.standard.object(forKey: rawValue) as? Bool ?? true }
}

// MARK: - Charger

final class PowerWatcher {
    private let onPlug: (Int) -> Void
    private var onAC = PowerWatcher.readAC().onAC

    init(onPlug: @escaping (Int) -> Void) {
        self.onPlug = onPlug
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            Unmanaged<PowerWatcher>.fromOpaque(ctx).takeUnretainedValue().check()
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        }
    }

    private func check() {
        let now = Self.readAC()
        if now.onAC && !onAC { onPlug(now.battery) }
        onAC = now.onAC
    }

    static func readAC() -> (onAC: Bool, battery: Int) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return (false, 100) }
        var ac = false, battery = 100
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any] else { continue }
            ac = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            battery = d[kIOPSCurrentCapacityKey] as? Int ?? battery
        }
        return (ac, battery)
    }
}

// MARK: - Volume

final class VolumeWatcher {
    private let onChange: (Double, Bool) -> Void
    private var device = AudioDeviceID(0)
    private var last: (Double, Bool)?

    init(onChange: @escaping (Double, Bool) -> Void) {
        self.onChange = onChange
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { [weak self] _, _ in
            self?.attach(notify: false)
        }
        attach(notify: false)
    }

    private func attach(notify: Bool) {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
              id != device else { return }
        device = id
        // Ganti perangkat (mis. earphone dicolok): catat level baru tanpa memunculkan notifikasi.
        last = read()
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            var a = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput,
                                               mElement: kAudioObjectPropertyElementMain)
            AudioObjectAddPropertyListenerBlock(id, &a, .main) { [weak self] _, _ in
                guard let self, id == self.device else { return }
                self.changed()
            }
        }
    }

    private func changed() {
        guard let now = read() else { return }
        if let last, abs(last.0 - now.0) < 0.001 && last.1 == now.1 { return }
        last = now
        onChange(now.0, now.1)
    }

    private func read() -> (Double, Bool)? {
        var volume = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                                           mScope: kAudioDevicePropertyScopeOutput,
                                           mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(device, &a, 0, nil, &size, &volume) == noErr else { return nil }
        var mute = UInt32(0)
        size = UInt32(MemoryLayout<UInt32>.size)
        a.mSelector = kAudioDevicePropertyMute
        _ = AudioObjectGetPropertyData(device, &a, 0, nil, &size, &mute)
        return (Double(volume), mute != 0)
    }
}

// MARK: - Kecerahan

/// macOS tidak punya API publik untuk kecerahan layar bawaan, jadi dipakai DisplayServices (privat)
/// dan dibaca berkala. Perubahan kecil bertahap (auto-brightness) diabaikan.
final class BrightnessWatcher {
    private typealias Getter = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private let get: Getter?
    private let display: UInt32
    private var last: Float = -1
    private var timer: Timer?
    private let onChange: (Double) -> Void

    init(onChange: @escaping (Double) -> Void) {
        self.onChange = onChange
        let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
        get = dlsym(handle, "DisplayServicesGetBrightness").map { unsafeBitCast($0, to: Getter.self) }
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count = UInt32(0)
        CGGetOnlineDisplayList(8, &ids, &count)
        display = ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
        guard get != nil else { return }
        last = read() ?? -1
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        timer?.tolerance = 0.1
    }

    private func read() -> Float? {
        var value: Float = 0
        guard let get, get(display, &value) == 0 else { return nil }
        return value
    }

    private func tick() {
        guard let now = read() else { return }
        defer { last = now }
        // Tombol kecerahan melompat 1/16 (~0.06); auto-brightness bergeser sedikit demi sedikit.
        if last >= 0 && abs(now - last) >= 0.04 { onChange(Double(now)) }
    }
}

// MARK: - Bluetooth

/// Earphone (Bluetooth klasik) lewat IOBluetooth; mouse & keyboard (termasuk BLE) lewat IOKit HID.
final class BluetoothWatcher: NSObject {
    private let onEvent: (String, NotchNotice.DeviceKind, Bool, Int?) -> Void
    private var connectNote: IOBluetoothUserNotification?
    private let started = Date()
    private var port: IONotificationPortRef?
    private var hidDevices: [UInt64: (name: String, kind: NotchNotice.DeviceKind)] = [:]
    private var recent: [String: Date] = [:]

    init(onEvent: @escaping (String, NotchNotice.DeviceKind, Bool, Int?) -> Void) {
        self.onEvent = onEvent
        super.init()
        connectNote = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(connected(_:device:)))
        watchHID()
    }

    /// Perangkat yang sudah tersambung saat Poni dibuka ikut "tersambung": jangan dimunculkan.
    private var warmedUp: Bool { Date().timeIntervalSince(started) > 3 }

    private func emit(_ name: String, _ kind: NotchNotice.DeviceKind, _ connected: Bool, _ battery: Int?) {
        let key = "\(name)|\(connected)"
        if let t = recent[key], Date().timeIntervalSince(t) < 2 { return }
        recent[key] = Date()
        onEvent(name, kind, connected, battery)
    }

    // Klasik: hanya audio, supaya mouse/keyboard tidak dobel dengan jalur HID.
    @objc private func connected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        device.register(forDisconnectNotification: self, selector: #selector(disconnected(_:device:)))
        guard warmedUp, device.deviceClassMajor == 0x04 else { return }
        emit(device.name ?? L("Perangkat audio", "Audio device"), .headphones, true, nil)
    }

    @objc private func disconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard device.deviceClassMajor == 0x04 else { return }
        emit(device.name ?? L("Perangkat audio", "Audio device"), .headphones, false, nil)
    }

    // MARK: HID

    private func watchHID() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)
        let context = Unmanaged.passUnretained(self).toOpaque()
        var added: io_iterator_t = 0
        var removed: io_iterator_t = 0
        IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, IOServiceMatching("IOHIDDevice"), { ctx, it in
            guard let ctx else { return }
            Unmanaged<BluetoothWatcher>.fromOpaque(ctx).takeUnretainedValue().hidAdded(it)
        }, context, &added)
        hidAdded(added)
        IOServiceAddMatchingNotification(port, kIOTerminatedNotification, IOServiceMatching("IOHIDDevice"), { ctx, it in
            guard let ctx else { return }
            Unmanaged<BluetoothWatcher>.fromOpaque(ctx).takeUnretainedValue().hidRemoved(it)
        }, context, &removed)
        hidRemoved(removed)
    }

    private func hidAdded(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let transport = Self.property(service, "Transport") as? String ?? ""
            guard transport.lowercased().contains("bluetooth") else { continue }
            let page = Self.property(service, "PrimaryUsagePage") as? Int ?? 0
            let usage = Self.property(service, "PrimaryUsage") as? Int ?? 0
            guard page == 1, usage == 2 || usage == 6 else { continue }
            let name = Self.property(service, "Product") as? String ?? (usage == 2 ? "Mouse" : "Keyboard")
            let kind: NotchNotice.DeviceKind = usage == 2 ? .mouse : .keyboard
            var id: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(service, &id)
            hidDevices[id] = (name, kind)
            if warmedUp { emit(name, kind, true, Self.property(service, "BatteryPercent") as? Int) }
        }
    }

    private func hidRemoved(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var id: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(service, &id)
            guard let device = hidDevices.removeValue(forKey: id) else { continue }
            emit(device.name, device.kind, false, nil)
        }
    }

    private static func property(_ service: io_object_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}

// MARK: - Tampilan

extension NotchNotice {
    /// Sama untuk notifikasi sejenis, supaya geser volume tidak memicu transisi ulang.
    var kindKey: String {
        switch kind {
        case .charge: "charge"
        case .volume: "volume"
        case .brightness: "brightness"
        case .bluetooth(let name, _, let connected, _): "bt-\(name)-\(connected)"
        case .claude(let project, let ask): "claude-\(project)-\(ask)"
        }
    }
}

private let green = Color(hex: 0x30D158)
private let red = Color(hex: 0xFF6961)

struct NoticeLeft: View {
    let notice: NotchNotice
    var p: Palette

    var body: some View {
        HStack(spacing: 8) {
            icon
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 20)
            Text(label)
                .font(.system(size: 12.5, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(.white)
    }

    @ViewBuilder
    private var icon: some View {
        switch notice.kind {
        case .charge:
            Image(systemName: "bolt.fill").foregroundStyle(green).symbolEffect(.bounce, value: notice.id)
        case .volume(let level, let muted):
            Image(systemName: muted || level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                  variableValue: muted ? 0 : level)
                .contentTransition(.symbolEffect(.replace))
        case .brightness(let level):
            Image(systemName: "sun.max.fill", variableValue: level)
        case .bluetooth(_, let device, let connected, _):
            Image(systemName: Self.symbol(device))
                .foregroundStyle(connected ? .white : .white.opacity(0.55))
                .symbolEffect(.bounce, value: notice.id)
        case .claude(_, let ask):
            Image(systemName: ask ? "hand.raised.fill" : "checkmark.circle.fill")
                .foregroundStyle(ask ? Color(hex: 0xFF9F0A) : green)
                .symbolEffect(.bounce, value: notice.id)
        }
    }

    private var label: String {
        switch notice.kind {
        case .charge: L("Mengisi daya", "Charging")
        case .volume(_, let muted): muted ? L("Senyap", "Muted") : "Volume"
        case .brightness: L("Kecerahan", "Brightness")
        case .bluetooth(let name, _, _, _): name
        case .claude(let project, _): project
        }
    }

    static func symbol(_ kind: NotchNotice.DeviceKind) -> String {
        switch kind {
        case .headphones: "headphones"
        case .mouse: "computermouse.fill"
        case .keyboard: "keyboard.fill"
        case .other: "dot.radiowaves.left.and.right"
        }
    }
}

struct NoticeRight: View {
    let notice: NotchNotice
    var p: Palette

    var body: some View {
        switch notice.kind {
        case .charge(let level):
            battery(level, color: green)
        case .volume(let level, let muted):
            bar(muted ? 0 : level)
        case .brightness(let level):
            bar(level)
        case .bluetooth(_, _, let connected, let level):
            HStack(spacing: 8) {
                if let level, connected { battery(level, color: .white) }
                Text(connected ? L("Tersambung", "Connected") : L("Terputus", "Disconnected"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(connected ? .white.opacity(0.62) : red)
            }
        case .claude(_, let ask):
            Text(ask ? L("Butuh izin", "Needs permission") : L("Selesai", "Done"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ask ? Color(hex: 0xFF9F0A) : green)
        }
    }

    private func bar(_ value: Double) -> some View {
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.22))
                Capsule().fill(p.limeViz ? Color(hex: 0xD7F25C) : .white)
                    .frame(width: 70 * min(max(value, 0), 1))
            }
            .frame(width: 70, height: 5)
            Text("\(Int((value * 100).rounded()))")
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 24, alignment: .trailing)
                .contentTransition(.numericText())
        }
        .animation(.spring(duration: 0.3, bounce: 0.2), value: value)
    }

    private func battery(_ level: Int, color: Color) -> some View {
        HStack(spacing: 5) {
            Text("\(level)%")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5).strokeBorder(.white.opacity(0.45), lineWidth: 1.2)
                RoundedRectangle(cornerRadius: 1.5).fill(color)
                    .frame(width: max(2, 17.6 * Double(level) / 100))
                    .padding(2.2)
            }
            .frame(width: 24, height: 12)
        }
    }
}
