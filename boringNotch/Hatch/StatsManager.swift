//
//  StatsManager.swift
//  Hatch
//
//  CPU and memory for the Stats tab, with a short rolling history.
//  Sampling only runs while the Stats tab is on screen, so it costs
//  nothing when the notch is closed. The history is kept between opens.
//

import Darwin
import Foundation

@MainActor
final class StatsManager: ObservableObject {
    static let shared = StatsManager()

    enum Pressure: String { case normal = "Normal", elevated = "Elevated", critical = "Critical" }

    /// How many samples the CPU graph shows (one column each).
    static let historyLength = 27

    @Published private(set) var cpu: Double = 0                 // 0...1
    @Published private(set) var cpuHistory: [Double] = []       // oldest first
    @Published private(set) var ramUsed: Double = 0             // bytes
    @Published private(set) var ramPeak: Double = 0             // 0...1 since launch
    @Published private(set) var pressure: Pressure = .normal
    let ramTotal = Double(ProcessInfo.processInfo.physicalMemory)

    var ram: Double { ramTotal > 0 ? ramUsed / ramTotal : 0 }
    var cpuPeak: Double { cpuHistory.max() ?? cpu }
    var cpuLow: Double { cpuHistory.min() ?? cpu }
    var cpuAverage: Double { cpuHistory.isEmpty ? cpu : cpuHistory.reduce(0, +) / Double(cpuHistory.count) }

    private var timer: Timer?
    private var subscribers = 0
    private var lastCPUTicks: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?

    /// Call from onAppear. Reference counted so overlapping views are safe.
    func start() {
        subscribers += 1
        guard timer == nil else { return }
        _ = readCPU() // prime the tick counters
        sampleMemory()
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
        t.tolerance = 0.3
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
    }

    private func sample() {
        cpu = readCPU()
        var history = cpuHistory
        history.append(cpu)
        if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }
        cpuHistory = history
        sampleMemory()
    }

    private func sampleMemory() {
        ramUsed = readRAMUsed()
        ramPeak = max(ramPeak, ram)
        pressure = readPressure()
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

    // MARK: Memory

    private func readRAMUsed() -> Double {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return ramUsed }
        let pageSize = Double(vm_kernel_page_size)
        // Same breakdown Activity Monitor uses for "Memory Used": app + wired + compressed.
        let used = (Double(stats.internal_page_count) - Double(stats.purgeable_count)
                    + Double(stats.wire_count) + Double(stats.compressor_page_count)) * pageSize
        return min(max(used, 0), ramTotal)
    }

    /// The same signal Activity Monitor's memory pressure graph uses.
    private func readPressure() -> Pressure {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return pressure }
        switch level {
        case 4: return .critical
        case 2: return .elevated
        default: return .normal
        }
    }
}
