import Foundation
import Testing
@testable import CCUsageCore

@Suite struct NotchPreferencesTests {
    /// Os módulos que pedem permissão do sistema não podem nascer ligados: a
    /// assinatura ad-hoc faz o macOS esquecer a permissão a cada versão.
    @Test func permissionModulesStartOff() {
        let p = NotchPreferences()
        #expect(p.enabled && !p.menuBarIcon)
        #expect(!p.mail && !p.phone)
    }

    /// Payload de uma versão com menos campos mantém o que tinha e completa o
    /// resto com o padrão, em vez de descartar tudo.
    @Test func olderPayloadKeepsItsFieldsAndDefaultsTheRest() throws {
        let p = try JSONDecoder().decode(NotchPreferences.self,
                                         from: Data(#"{"mail":true,"meetingLead":30}"#.utf8))
        #expect(p.mail && p.meetingLead == 30)
        #expect(p.music && p.awayMinutes == 2)
    }

    /// O app nunca fica sem porta: ilha desligada traz a barra de volta.
    @Test func menuBarComesBackWhenTheIslandIsOff() {
        var p = NotchPreferences()
        #expect(!p.showsMenuBarIcon)
        p.enabled = false
        #expect(p.showsMenuBarIcon)
    }

    @MainActor
    @Test func choicesSurviveARestart() {
        let defaults = UserDefaults(suiteName: "notch-test-\(UUID().uuidString)")!
        let first = AppSettings(defaults: defaults, detectPlan: { nil })
        first.notch.mail = true
        first.notch.meetingLead = 15
        let second = AppSettings(defaults: defaults, detectPlan: { nil })
        #expect(second.notch.mail && second.notch.meetingLead == 15)
    }
}
