import Foundation

/// Uma leitura dos contadores do Mac. Os contadores só crescem; uso e taxa saem
/// da diferença entre duas leituras, em `SystemStats`.
public struct SystemSample: Equatable, Sendable {
    /// Ticks de CPU somados de todos os núcleos: ocupados (usuário, sistema,
    /// nice) e ociosos.
    public var cpuBusy: UInt64
    public var cpuIdle: UInt64
    /// Bytes recebidos e enviados por todas as interfaces, menos a de loopback.
    public var netIn: UInt64
    public var netOut: UInt64
    public var at: Date

    public init(cpuBusy: UInt64, cpuIdle: UInt64, netIn: UInt64, netOut: UInt64, at: Date) {
        self.cpuBusy = cpuBusy
        self.cpuIdle = cpuIdle
        self.netIn = netIn
        self.netOut = netOut
        self.at = at
    }
}

/// O que a aba Sistema mostra, calculado de duas leituras seguidas.
public struct SystemStats: Equatable, Sendable {
    /// 0–1, a fração do tempo de CPU ocupada entre as leituras.
    public var cpu: Double?
    /// Bytes por segundo.
    public var download: Double?
    public var upload: Double?

    public init(cpu: Double? = nil, download: Double? = nil, upload: Double? = nil) {
        self.cpu = cpu
        self.download = download
        self.upload = upload
    }

    /// Sem leitura anterior não há o que medir: tudo fica `nil`, e a tela mostra
    /// "—" em vez de um zero que pareceria medido. Contador que voltou (a
    /// interface caiu e subiu, o Mac acordou) também não vira taxa negativa.
    public static func between(_ old: SystemSample?, _ new: SystemSample) -> SystemStats {
        guard let old else { return SystemStats() }
        var out = SystemStats()
        if new.cpuBusy >= old.cpuBusy, new.cpuIdle >= old.cpuIdle {
            let busy = Double(new.cpuBusy - old.cpuBusy), idle = Double(new.cpuIdle - old.cpuIdle)
            if busy + idle > 0 { out.cpu = busy / (busy + idle) }
        }
        let seconds = new.at.timeIntervalSince(old.at)
        if seconds > 0 {
            if new.netIn >= old.netIn { out.download = Double(new.netIn - old.netIn) / seconds }
            if new.netOut >= old.netOut { out.upload = Double(new.netOut - old.netOut) / seconds }
        }
        return out
    }
}
