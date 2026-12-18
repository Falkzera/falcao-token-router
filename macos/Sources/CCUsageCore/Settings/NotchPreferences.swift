import Foundation

/// O que a ilha (o painel em volta do notch) mostra e avisa.
///
/// Os módulos que pedem permissão do sistema (Calendário, Mail, Lembretes)
/// nascem desligados, e o pedido só sai quando a pessoa liga o módulo: o app é assinado ad-hoc, o macOS identifica o binário pelo hash e
/// esquece a permissão a cada versão nova. Pedir de fábrica seria pedir de novo
/// a cada atualização para quem nem usa.
public struct NotchPreferences: Codable, Equatable, Sendable {
    /// A ilha no topo da tela. Desligada, o app volta a ser só o ícone da barra.
    public var enabled = true
    /// O ícone da barra de menus junto com a ilha. A ilha o substitui de
    /// fábrica; quem prefere a barra liga de volta aqui.
    public var menuBarIcon = false
    public var music = true
    public var agenda = false
    public var mail = false
    public var phone = false
    /// CPU, memória, disco, rede e bateria do Mac. Fora do assunto do app, por
    /// isso desligado de fábrica: é para quem quer a ilha no lugar de um monitor.
    public var system = false
    /// Minutos antes da reunião em que a ilha começa a contagem.
    public var meetingLead = 10
    /// O iPhone só é avisado depois desse tempo sem teclado e mouse no Mac
    /// (0 = sempre): quem está na frente do Mac já vê a ilha.
    public var awayMinutes = 2

    public init() {}

    /// As preferências de quem já usava o app antes da ilha (payload salvo, mas
    /// sem `notch`): a ilha entra, e o ícone da barra, que era a porta dessa
    /// pessoa, fica. Instalação nova começa só com a ilha.
    public static let upgrading: NotchPreferences = {
        var p = NotchPreferences()
        p.menuBarIcon = true
        return p
    }()

    /// Campo ausente vale o padrão: um payload de uma versão anterior, com
    /// menos campos, não pode derrubar as outras preferências.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = NotchPreferences()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        menuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .menuBarIcon) ?? d.menuBarIcon
        music = try c.decodeIfPresent(Bool.self, forKey: .music) ?? d.music
        agenda = try c.decodeIfPresent(Bool.self, forKey: .agenda) ?? d.agenda
        mail = try c.decodeIfPresent(Bool.self, forKey: .mail) ?? d.mail
        phone = try c.decodeIfPresent(Bool.self, forKey: .phone) ?? d.phone
        system = try c.decodeIfPresent(Bool.self, forKey: .system) ?? d.system
        meetingLead = try c.decodeIfPresent(Int.self, forKey: .meetingLead) ?? d.meetingLead
        awayMinutes = try c.decodeIfPresent(Int.self, forKey: .awayMinutes) ?? d.awayMinutes
    }

    /// A barra de menus aparece quando pedida, e sempre que a ilha está
    /// desligada: o app nunca pode ficar sem nenhuma porta de entrada.
    public var showsMenuBarIcon: Bool { menuBarIcon || !enabled }
}
