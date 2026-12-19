//
//  StatsManager.swift
//  Hatch
//
//  Lightweight system stats (CPU, RAM, disk, GPU, network).
//  Sampling only runs while the Stats tab is on screen, so it costs nothing when the notch is closed.
//

import Darwin
import Foundation
import IOKit

@MainActor
final class StatsManager: ObservableObject {
    static let shared = StatsManager()

    @Published private(set) var cpu: Double = 0       // 0...1
    @Published private(set) var ram: Double = 0       // 0...1
    @Published private(set) var disk: Double = 0      // 0...1
    @Published private(set) var gpu: Double? = nil    // 0...1, nil if unavailable
    @Published private(set) var downBytesPerSec: Double = 0
    @Published private(set) var upBytesPerSec: Double = 0

    private var timer: Timer?
    private var subscribers = 0
    private var lastCPUTicks: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?
    private var lastNet: (down: UInt64, up: UInt64, at: Date)?

    /// Call from onAppear. Reference counted so overlapping views are safe.
    func start() {
        subscribers += 1
        guard timer == nil else { return }
        sample()
        let t = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Call from onDisappear.
    func stop() {
        subscribers = max(0, subscribers - 1)
        guard subscribers == 0 else { return }
        timer?.invalidate()
        timer = nil
        lastCPUTicks = nil
        lastNet = nil
    }

    private func sample() {
        cpu = readCPU()
        ram = readRAM()
        disk = readDisk()
        gpu = readGPU()
        readNetwork()
    }

    // MARK: CPU

    private func readCPU() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return cpu }
        let now = (user: info.cpu_ticks.0, system: info.cpu_ticks.1, idle: info.cpu_ticks.2, nice: info.cpu_ticks.3)
        defer { lastCPUTicks = now }
        guard let last = lastCPUTicks else { return 0 }
        let user = Double(now.user &- last.user)
        let system = Double(now.system &- last.system)
        let idle = Double(now.idle &- last.idle)
        let nice = Double(now.nice &- last.nice)
        let total = user + system + idle + nice
        return total > 0 ? (user + system + nice) / total : 0
    }

    // MARK: RAM

    private func readRAM() -> Double {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return ram }
        let pageSize = Double(vm_kernel_page_size)
        // Same breakdown Activity Monitor uses for "Memory Used": app + wired + compressed.
        let used = (Double(stats.internal_page_count) - Double(stats.purgeable_count)
                    + Double(stats.wire_count) + Double(stats.compressor_page_count)) * pageSize
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        return min(max(used / total, 0), 1)
    }

    // MARK: Disk

    private func readDisk() -> Double {
        let url = URL(fileURLWithPath: "/")
        guard let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
              let total = values.volumeTotalCapacity,
              let free = values.volumeAvailableCapacityForImportantUsage,
              total > 0 else { return disk }
        return min(max(1 - Double(free) / Double(total), 0), 1)
    }

    // MARK: GPU

    private func readGPU() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        var best: Double?
        var service = IOIteratorNext(iterator)
        while service != 0 {
            var props: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = props?.takeRetainedValue() as? [String: Any],
               let perf = dict["PerformanceStatistics"] as? [String: Any],
               let util = (perf["Device Utilization %"] as? NSNumber)?.doubleValue {
                best = max(best ?? 0, util / 100)
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        return best
    }

    // MARK: Network

    private func readNetwork() {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return }
        defer { freeifaddrs(addrs) }
        var down: UInt64 = 0
        var up: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            let ifa = p.pointee
            let flags = Int32(ifa.ifa_flags)
            if let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
               (flags & IFF_LOOPBACK) == 0, (flags & IFF_UP) != 0, let data = ifa.ifa_data {
                let d = data.assumingMemoryBound(to: if_data.self).pointee
                down += UInt64(d.ifi_ibytes)
                up += UInt64(d.ifi_obytes)
            }
            ptr = ifa.ifa_next
        }
        let now = Date()
        if let last = lastNet {
            let dt = now.timeIntervalSince(last.at)
            if dt > 0 {
                downBytesPerSec = Double(down >= last.down ? down - last.down : 0) / dt
                upBytesPerSec = Double(up >= last.up ? up - last.up : 0) / dt
            }
        }
        lastNet = (down, up, now)
    }
}
