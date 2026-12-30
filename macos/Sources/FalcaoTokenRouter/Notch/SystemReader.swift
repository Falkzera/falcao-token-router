import Darwin
import Foundation
import IOKit.ps
import CCUsageCore

/// Memória, disco e bateria: o que se lê de uma vez, sem precisar de duas leituras.
struct SystemSnapshot: Equatable {
    var memoryUsed: UInt64 = 0
    var memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    var diskFree: Int64?
    var diskTotal: Int64?
    /// 0–1; nil em Mac sem bateria.
    var battery: Double?
    var charging = false
}

/// Os contadores do Mac, pelas APIs do próprio sistema (Mach, `getifaddrs`,
/// IOKit). Nenhuma pede permissão e nenhuma faz rede: os bytes da rede são os
/// contadores das interfaces.
enum SystemReader {
    static func sample() -> SystemSample {
        var busy: UInt64 = 0, idle: UInt64 = 0
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let ok = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        if ok == KERN_SUCCESS {
            let t = load.cpu_ticks  // (user, system, idle, nice)
            busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3)
            idle = UInt64(t.2)
        }

        var rx: UInt64 = 0, tx: UInt64 = 0
        var list: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&list) == 0 {
            var p = list
            while let ifa = p?.pointee {
                // AF_LINK traz os contadores da interface; loopback não é rede.
                if ifa.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
                   String(cString: ifa.ifa_name) != "lo0",
                   let data = ifa.ifa_data?.assumingMemoryBound(to: if_data.self).pointee {
                    rx += UInt64(data.ifi_ibytes)
                    tx += UInt64(data.ifi_obytes)
                }
                p = ifa.ifa_next
            }
            freeifaddrs(list)
        }
        return SystemSample(cpuBusy: busy, cpuIdle: idle, netIn: rx, netOut: tx, at: .now)
    }

    static func snapshot() -> SystemSnapshot {
        var out = SystemSnapshot()

        // "Usada" como no Monitor de Atividade: ativa + residente + comprimida.
        // Cache de arquivo fica de fora; o sistema o devolve quando precisa.
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let ok = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        if ok == KERN_SUCCESS {
            let page = UInt64(getpagesize())
            let app = UInt64(vm.internal_page_count) - min(UInt64(vm.purgeable_count), UInt64(vm.internal_page_count))
            out.memoryUsed = (app + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * page
        }

        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        if let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) {
            out.diskFree = v.volumeAvailableCapacityForImportantUsage
            out.diskTotal = v.volumeTotalCapacity.map(Int64.init)
        }

        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as Array
        for source in sources {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let now = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0
            else { continue }
            out.battery = Double(now) / Double(max)
            out.charging = d[kIOPSIsChargingKey] as? Bool ?? false
        }
        return out
    }
}
