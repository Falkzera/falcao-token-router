import SwiftUI
import CCUsageCore

/// O uso ao lado do notch: o anel e a % da conta que a barra nomearia.
///
/// Sem o nome da conta, de propósito: a ilha fica ACIMA dos itens da barra, e
/// cada ponto de asa esconde um pedaço dela — com o nome inteiro, uma barra
/// cheia perdia ícones à direita do notch e menus à esquerda (revisão do PR,
/// 12/2026). O nome continua no painel aberto. A cor fica só no anel, como no
/// painel: texto colorido ao lado do filhote branco virava cores disputando o
/// mesmo canto.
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
                .help(Text(verbatim: headline?.name ?? ""))
        }
        .fixedSize()
    }
}
