import Foundation
import Testing
@testable import CCUsageCore

@Suite struct SystemStatsTests {
    private func sample(busy: UInt64, idle: UInt64, rx: UInt64, tx: UInt64, at: Double) -> SystemSample {
        SystemSample(cpuBusy: busy, cpuIdle: idle, netIn: rx, netOut: tx, at: Date(timeIntervalSince1970: at))
    }

    @Test func usageAndRatesComeFromTheDifference() {
        let a = sample(busy: 100, idle: 300, rx: 1_000, tx: 500, at: 0)
        let b = sample(busy: 130, idle: 370, rx: 5_000, tx: 1_500, at: 2)
        let s = SystemStats.between(a, b)
        #expect(s.cpu == 0.3)
        #expect(s.download == 2_000)
        #expect(s.upload == 500)
    }

    /// A primeira leitura não tem com o que comparar: nada de zero fingindo medida.
    @Test func firstSampleMeasuresNothing() {
        #expect(SystemStats.between(nil, sample(busy: 1, idle: 1, rx: 1, tx: 1, at: 0)) == SystemStats())
    }

    /// Contador que voltou (interface reiniciada, Mac acordando) não vira taxa negativa.
    @Test func counterThatWentBackIsIgnored() {
        let a = sample(busy: 100, idle: 300, rx: 9_000, tx: 500, at: 0)
        let b = sample(busy: 130, idle: 370, rx: 10, tx: 900, at: 1)
        let s = SystemStats.between(a, b)
        #expect(s.download == nil)
        #expect(s.upload == 400)
    }
}
