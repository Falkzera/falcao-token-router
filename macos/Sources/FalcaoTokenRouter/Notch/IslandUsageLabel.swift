import SwiftUI
import CCUsageCore

/// O uso ao lado do notch: o anel, a % e o nome inteiro da conta ativa.
///
/// Não é o `MenuBarLabel`: lá o nome é encurtado (`equ4`) para caber na barra e
/// o texto inteiro ganha a cor do semáforo. Aqui há espaço, e a cor fica só no
/// anel, como no painel: texto colorido ao lado de um equalizador verde e de um
/// filhote branco virava três cores disputando o mesmo canto.
struct IslandUsageLabel: View {
    let snapshot: UsageSnapshot
    let router: RouterConfigStore

    var body: some View {
        let headline = MenuBarLabel.headline(router: router)
        let fraction = headline.map { $0.fraction } ?? snapshot.session.fraction
        HStack(spacing: 5) {
            GaugeMark(fraction: fraction ?? 0, lineWidth: 2.4)
                .foregroundStyle(fraction.map(UsageColor.bar) ?? .secondary)
                .frame(width: 14, height: 14)
            Text(verbatim: fraction.map(Format.percent) ?? "—")
                .font(.callout.weight(.semibold).monospacedDigit())
            if let name = headline?.name {
                Text(verbatim: name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .fixedSize()
    }
}
