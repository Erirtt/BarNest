import Foundation
import Darwin
import SwiftUI

/// 整机 CPU 占用采样（聚合全部核心），用相邻两次 tick 计数差值计算。
/// 来自编译验证过的 mach host_statistics(HOST_CPU_LOAD_INFO) 实现。
final class CPUSampler {
    private var previous: host_cpu_load_info?

    /// 返回 0...100 的整机 CPU 占用百分比；首次调用无差值，返回 0。
    func usage() -> Double {
        var size = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        var info = host_cpu_load_info()

        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        let result = withUnsafeMutablePointer(to: &info) { infoPtr -> kern_return_t in
            infoPtr.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { intPtr in
                host_statistics(host, HOST_CPU_LOAD_INFO, intPtr, &size)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        defer { previous = info }
        guard let prev = previous else { return 0 }

        // cpu_ticks: .0=USER .1=SYSTEM .2=IDLE .3=NICE，用 &- 防止计数回绕。
        let user   = Double(info.cpu_ticks.0 &- prev.cpu_ticks.0)
        let system = Double(info.cpu_ticks.1 &- prev.cpu_ticks.1)
        let idle   = Double(info.cpu_ticks.2 &- prev.cpu_ticks.2)
        let nice   = Double(info.cpu_ticks.3 &- prev.cpu_ticks.3)

        let busy = user + system + nice
        let total = busy + idle
        guard total > 0 else { return 0 }
        return (busy / total) * 100.0
    }
}

/// 整机内存采样：总物理内存 + 已用（active+wired+compressed）。
enum MemorySampler {
    static func usage() -> (used: UInt64, total: UInt64) {
        var total: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        sysctlbyname("hw.memsize", &total, &size, nil, 0)

        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        var pageSize: vm_size_t = 0
        host_page_size(host, &pageSize)
        let page = UInt64(pageSize)

        var vmStats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let kr = withUnsafeMutablePointer(to: &vmStats) { statsPtr -> kern_return_t in
            statsPtr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(host, HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return (0, total) }

        let active     = UInt64(vmStats.active_count)
        let wired      = UInt64(vmStats.wire_count)
        let compressed = UInt64(vmStats.compressor_page_count)
        return ((active + wired + compressed) * page, total)
    }
}

/// 在面板打开期间按固定节奏采样整机 CPU / 内存。
@MainActor
final class SystemStatsStore: ObservableObject {
    @Published private(set) var cpu: Double = 0
    @Published private(set) var memUsed: UInt64 = 0
    @Published private(set) var memTotal: UInt64 = 0
    @Published private(set) var cpuReady = false

    private let cpuSampler = CPUSampler()
    private var timer: Timer?
    private var primeTask: Task<Void, Never>?

    var memFraction: Double {
        memTotal > 0 ? Double(memUsed) / Double(memTotal) : 0
    }

    func start() {
        sample()                       // 第一次给 CPU 打底（返回 0）
        primeTask = Task { [weak self] in   // 0.7s 后再采一次，尽快得到真实 CPU 读数
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled, let self else { return }
            self.sample()
            self.cpuReady = true
        }
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        primeTask?.cancel()
        primeTask = nil
    }

    private func sample() {
        cpu = cpuSampler.usage()
        let m = MemorySampler.usage()
        memUsed = m.used
        memTotal = m.total
    }
}
