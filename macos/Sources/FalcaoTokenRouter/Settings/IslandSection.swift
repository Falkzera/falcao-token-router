import AppKit
import SwiftUI
import CCUsageCore

/// A seção da ilha nos Ajustes: ligar, o ícone da barra, e cada módulo.
///
/// Ligar um módulo que depende de permissão do sistema (Calendário, Lembretes)
/// é o momento de pedi-la, porque aí o pedido tem contexto. O Mail não tem
/// pedido: o Acesso Total ao Disco só se dá pelos Ajustes do Sistema, então a
/// seção mostra o caminho até lá.
struct IslandSection: View {
    @Bindable var settings: AppSettings
    let island: IslandState

    var body: some View {
        Section("settings.section.island") {
            Toggle("settings.island.enabled", isOn: $settings.notch.enabled)
            Text("settings.island.enabled.detail")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("settings.island.menuBar", isOn: $settings.notch.menuBarIcon)
                .disabled(!settings.notch.enabled)

            Toggle("settings.island.music", isOn: $settings.notch.music)

            Toggle("settings.island.agenda", isOn: Binding(
                get: { settings.notch.agenda },
                set: { on in
                    settings.notch.agenda = on
                    if on { island.requestAgenda() }
                }))
            if settings.notch.agenda {
                Picker("settings.island.meetingLead", selection: $settings.notch.meetingLead) {
                    ForEach([5, 10, 15, 30], id: \.self) { m in Text(verbatim: "\(m) min").tag(m) }
                }
            }

            Toggle("settings.island.mail", isOn: Binding(
                get: { settings.notch.mail },
                set: { on in
                    settings.notch.mail = on
                    island.refreshMail()
                }))
            if settings.notch.mail && island.mailError != nil {
                Text("notch.mail.noAccess").font(.caption).foregroundStyle(UsageColor.warning)
                Button("notch.mail.openPrivacy") {
                    NSWorkspace.shared.open(URL(string:
                        "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                }
            }

            Toggle("settings.island.system", isOn: $settings.notch.system)

            Toggle("settings.island.phone", isOn: Binding(
                get: { settings.notch.phone },
                set: { on in
                    settings.notch.phone = on
                    if on { island.requestPhone() }
                }))
            Text("settings.island.phone.detail")
                .font(.caption).foregroundStyle(.secondary)
            if settings.notch.phone {
                Picker("settings.island.away", selection: $settings.notch.awayMinutes) {
                    Text("settings.island.away.always").tag(0)
                    ForEach([2, 5, 10], id: \.self) { m in Text(verbatim: "\(m) min").tag(m) }
                }
                Button("settings.island.phone.test") {
                    island.notifyPhone(String(localized: "notch.phone.test.title"),
                                       String(localized: "notch.phone.test.body"), force: true)
                }
            }

            LabeledContent("settings.island.preview") {
                HStack(spacing: 6) {
                    preview("music.note", "notch.tab.music") { island.trigger(.track) }
                    preview("arrow.triangle.2.circlepath", "settings.island.preview.account") { island.trigger(.account) }
                    preview("envelope.fill", "notch.tab.mail") { island.trigger(.mail) }
                    preview("alarm.fill", "settings.island.preview.meeting") { island.meetingPreviewUntil = .now + 4 }
                }
            }
        }
    }

    /// Um botão que toca uma animação do filhote, para ver sem esperar o evento.
    private func preview(_ icon: String, _ help: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon) }
            .help(Text(help))
    }
}
