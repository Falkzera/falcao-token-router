import AppKit
import SwiftUI
import CCUsageCore

/// O que fica sempre visível: ícone, % do bloco de 5h e **qual conta**.
///
/// O nome não é enfeite: com várias contas rotacionando, um número sozinho não
/// diz de quem ele é — e nem o `/status` do Claude Code responde isso para as
/// contas que não estão servindo a sessão de agora.
struct MenuBarLabel: View {
    let snapshot: UsageSnapshot
    /// Os grupos do usuário. A barra mostra a conta ativa do grupo padrão; sem
    /// grupo nenhum, cai no medidor do perfil local.
    let router: RouterConfigStore

    /// A conta e a fração que a barra mostra, do mundo novo quando há grupos.
    private var headline: (name: String, fraction: Double?)? {
        Self.headline(router: router).map { (tiny($0.name), $0.fraction) }
    }

    /// O nome inteiro e a fração da conta que a barra nomeia. A ilha usa a
    /// mesma escolha, com o nome inteiro: ao lado do notch há espaço.
    @MainActor static func headline(router: RouterConfigStore) -> (name: String, fraction: Double?)? {
        // Grupo padrão primeiro; se não houver, o primeiro grupo com uma ativa.
        let groups = router.config.groups
        guard !groups.isEmpty else { return nil }
        let preferred = router.config.defaultGroup ?? groups.first
        for group in [preferred].compactMap({ $0 }) + groups {
            if let accountID = router.activeByGroup[group.id],
               let account = router.config.account(accountID) {
                return (account.label, router.usageSnapshot[accountID])
            }
        }
        return nil
    }

    /// O número da barra. Com grupos, é o da conta que a barra nomeia — e
    /// conta sem amostra ainda não tem número: "—", anel vazio. Até 10/2026 o
    /// vazio caía no medidor do `~/.claude` (o JSONL de outro perfil), e a barra
    /// colava esse % ao lado do nome da conta ativa.
    private var fraction: Double? {
        if let headline { return headline.fraction }
        return snapshot.session.fraction
    }

    private var tint: Color { UsageColor.menuBar(fraction) }

    var body: some View {
        HStack(spacing: 4) {
            Image(nsImage: GaugeMark.menuBarImage(fraction: fraction ?? 0))
                .renderingMode(.template)
            Text(verbatim: fraction.map(Format.percent) ?? "—")
                .monospacedDigit()
            if let name = headline?.name {
                Text(verbatim: name)
                    .font(.caption2)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(tint)
    }

    /// Nome mínimo para a barra: mantém os dígitos finais, que distinguem contas
    /// da mesma família (`equipe-4` → `equ4`).
    private func tiny(_ name: String) -> String {
        let digits = String(name.reversed().prefix(while: \.isNumber).reversed())
        let letters = name.dropLast(digits.count)
        return digits.isEmpty ? String(name.prefix(5)) : String(letters.prefix(3)) + digits
    }
}
