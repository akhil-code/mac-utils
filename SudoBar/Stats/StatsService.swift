import Darwin
import Foundation
import IOKit

/// Processor time since startup, in ticks. The counters wrap around.
struct CPUTicks: Equatable {
    var busy: UInt32
    var idle: UInt32
}

/// Bytes moved by one network interface since it came up.
struct NetworkBytes: Equatable {
    var received: UInt64
    var sent: UInt64
}

/// One reading. CPU and network are running totals, so a rate needs two readings.
struct StatsReading {
    var time: ContinuousClock.Instant
    var cpu: CPUTicks?
    var network: [String: NetworkBytes]
    /// From 0 to 1.
    var memory: Double?
    /// From 0 to 1.
    var gpu: Double?
}

@MainActor
protocol StatsService {
    func read() -> StatsReading
}

struct SystemStatsService: StatsService {
    private let host = mach_host_self()

    func read() -> StatsReading {
        StatsReading(time: .now, cpu: cpuTicks(), network: networkBytes(), memory: memoryUsed(), gpu: gpuUsed())
    }

    private func cpuTicks() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        let (user, system, idle, nice) = info.cpu_ticks
        return CPUTicks(busy: user &+ system &+ nice, idle: idle)
    }

    /// The same sum as "Memory Used" in Activity Monitor: app, wired and compressed memory.
    /// Cached files are left out because macOS frees them on demand.
    private func memoryUsed() -> Double? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        let app = max(Double(info.internal_page_count) - Double(info.purgeable_count), 0)
        let pages = app + Double(info.wire_count) + Double(info.compressor_page_count)
        return min(pages * Double(getpagesize()) / Double(ProcessInfo.processInfo.physicalMemory), 1)
    }

    /// Graphics drivers publish this in the I/O Registry. It isn't documented, so a missing
    /// value is expected and shown as unavailable. With several GPUs, the busiest one counts.
    private func gpuUsed() -> Double? {
        var iterator = io_iterator_t()
        let matching = IOServiceMatching("IOAccelerator")
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }

        var highest: Double?
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let property = IORegistryEntryCreateCFProperty(
                service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0
            )
            guard let statistics = property?.takeRetainedValue() as? [String: Any],
                  let percent = statistics["Device Utilization %"] as? Int else { continue }
            highest = max(highest ?? 0, min(max(Double(percent) / 100, 0), 1))
        }
        return highest
    }

    /// Only Wi-Fi and Ethernet ("en") interfaces. VPN and bridge traffic also passes through
    /// one of these, so adding those interfaces would count it twice.
    private func networkBytes() -> [String: NetworkBytes] {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, 6, nil, &length, nil, 0) == 0, length > 0 else { return [:] }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, 6, &buffer, &length, nil, 0) == 0 else { return [:] }

        var result: [String: NetworkBytes] = [:]
        buffer.withUnsafeBytes { bytes in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= length {
                let header = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { break }
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= length {
                    let message = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    if let name = interfaceName(message.ifm_index), name.hasPrefix("en") {
                        result[name] = NetworkBytes(
                            received: message.ifm_data.ifi_ibytes, sent: message.ifm_data.ifi_obytes
                        )
                    }
                }
                offset += Int(header.ifm_msglen)
            }
        }
        return result
    }

    private func interfaceName(_ index: UInt16) -> String? {
        var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
        return if_indextoname(UInt32(index), &name).map { String(cString: $0) }
    }
}
