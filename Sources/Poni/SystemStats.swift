import Foundation
import IOKit.ps

/// RAM & baterai. Hanya di-refresh saat notch terbuka.
final class SystemStats: ObservableObject {
    @Published private(set) var ramUsed: Double = 0
    @Published private(set) var battery = 100
    @Published private(set) var charging = false

    let ramTotal = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
    private var timer: Timer?

    var ramFraction: Double { ramTotal > 0 ? ramUsed / ramTotal : 0 }

    func start() {
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }
    }

    #if DEBUG
    func preview(ram: Double, battery: Int, charging: Bool) {
        ramUsed = ram
        self.battery = battery
        self.charging = charging
    }
    #endif

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        if result == KERN_SUCCESS {
            // Sama seperti "Memory Used" di Activity Monitor: app + wired + compressed.
            let app = UInt64(stats.internal_page_count) - UInt64(stats.purgeable_count)
            let pages = app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
            ramUsed = Double(pages) * Double(vm_kernel_page_size) / 1_073_741_824
        }

        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any] else { continue }
            if let capacity = d[kIOPSCurrentCapacityKey] as? Int { battery = capacity }
            let onAC = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            charging = (d[kIOPSIsChargingKey] as? Bool ?? false) || onAC
        }
    }
}
