import AppKit
import SwiftUI

/// O tamanho do notch da tela, ou de uma pílula equivalente em tela sem notch.
struct NotchGeometry: Equatable {
    var width: CGFloat
    var height: CGFloat

    init(width: CGFloat, height: CGFloat) {
        self.width = width
        self.height = height
    }

    init(screen: NSScreen) {
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            self.init(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top)
        } else {
            // Tela sem notch (monitor externo, Mac antigo): a pílula ocupa a altura
            // da barra de menus no mesmo lugar, e o app continua tendo uma porta.
            self.init(width: 180, height: NSStatusBar.system.thickness)
        }
    }
}

enum NotchLayout {
    /// Teto de cada asa: a ilha fica acima da barra de menus, e cada ponto de
    /// asa esconde um pedaço dela.
    static let maxWing: CGFloat = 100
    /// O respiro entre o conteúdo das asas e a ponta da ilha.
    static let edge: CGFloat = 10
    /// A faixa que aparece embaixo do notch fechado (música, e-mail).
    static let peekHeight: CGFloat = 58
    /// A coluna de abas que flutua à esquerda da ilha aberta: botão e vão.
    static let rail: CGFloat = 50
    /// Cada botão da coluna de abas e o vão entre eles.
    static let railButton: CGFloat = 38
    static let railSpacing: CGFloat = 10
    /// O vão entre a faixa do notch e o primeiro botão da coluna.
    static let railTop: CGFloat = 8

    /// Altura da coluna de abas, que começa logo abaixo da faixa do notch.
    static func railHeight(tabs: Int) -> CGFloat {
        CGFloat(tabs) * railButton + CGFloat(max(tabs - 1, 0)) * railSpacing
    }
    /// A janela tem o tamanho máximo; o desenho preto ocupa só o que o conteúdo pede.
    static let panel = CGSize(width: 680, height: 640)

    /// A largura de uma asa: o conteúdo dela com o respiro até a ponta, e nada
    /// quando ela não tem o que mostrar. Cada lado tem a sua: o lado vazio não
    /// cresce só para espelhar o outro.
    static func wing(content: CGFloat) -> CGFloat {
        content > 0 ? min(content + edge + 6, maxWing) : 0
    }
}

/// Estado do notch que a view observa.
@MainActor @Observable
final class NotchModel {
    let island: IslandState
    var geometry = NotchGeometry(width: 180, height: 32)
    var expanded = false
    /// Medidas pela view: a largura do conteúdo de cada asa.
    var leftContent: CGFloat = 0
    var rightContent: CGFloat = 0
    /// Medido pela view: o painel tem a altura do conteúdo, até o teto da janela.
    var expandedSize = CGSize(width: 360, height: 300)

    init(island: IslandState) { self.island = island }

    /// À direita só há asa com algo a mostrar: sessão esperando, reunião
    /// chegando, música tocando (fora do aviso, que já a mostra embaixo).
    var rightVisible: Bool {
        !island.waiting.isEmpty || island.meetingSoon != nil || (island.musicPlaying && island.peek != .music)
    }

    var left: CGFloat { NotchLayout.wing(content: leftContent) }
    var right: CGFloat { rightVisible ? NotchLayout.wing(content: rightContent) : 0 }

    /// A faixa do notch fechado: asa esquerda, o recorte, asa direita.
    var wingsWidth: CGFloat { geometry.width + left + right }
    /// Quanto o centro da faixa sai do centro da tela, para o recorte da faixa
    /// cair sobre o notch de verdade quando as asas têm larguras diferentes.
    var wingsOffset: CGFloat { (right - left) / 2 }
    /// A largura que cabe as duas asas com o desenho centrado (ilha aberta e aviso).
    var symmetricWidth: CGFloat { geometry.width + 2 * max(left, right) }

    /// Só fechada e sem aviso o desenho acompanha as asas; aberto, ou com a
    /// faixa de aviso, ele fica centrado na tela.
    var shapeOffset: CGFloat { expanded || island.peek != nil ? 0 : wingsOffset }

    var shapeSize: CGSize {
        if expanded { return expandedSize }
        guard island.peek != nil else { return CGSize(width: wingsWidth, height: geometry.height) }
        return CGSize(width: max(symmetricWidth, 380), height: geometry.height + NotchLayout.peekHeight)
    }
}

/// A janela do notch: um painel sem borda, acima da barra de menus, centrado no
/// notch da tela que tem um (senão, da tela principal).
///
/// Substitui o `MenuBarExtra` (12/2026). O ícone da barra era a única porta do
/// app e o macOS esconde item que não cabe numa barra cheia; o notch não disputa
/// espaço com ninguém.
@MainActor
final class NotchController {
    let model: NotchModel
    private let panel: NSPanel
    private var hoverTicks = 0
    private let onExpand: () -> Void

    init<Leading: View, Usage: View>(island: IslandState,
                                     @ViewBuilder leading: @escaping () -> Leading,
                                     @ViewBuilder usage: @escaping () -> Usage,
                                     onExpand: @escaping () -> Void) {
        self.model = NotchModel(island: island)
        self.onExpand = onExpand
        panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        panel.level = .mainMenu + 3
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.contentView = NSHostingView(rootView: NotchView(model: model, leading: leading, usage: usage))
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
        // ponytail: consulta a posição do mouse 10x/s; um monitor global de eventos
        // se isso um dia aparecer no consumo.
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.trackMouse() }
        }
    }

    func show() {
        place()
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
        model.expanded = false
        panel.ignoresMouseEvents = true
    }

    private var screen: NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    private func place() {
        model.geometry = NotchGeometry(screen: screen)
        let f = screen.frame, s = NotchLayout.panel
        panel.setFrame(NSRect(x: f.midX - s.width / 2, y: f.maxY - s.height, width: s.width, height: s.height),
                       display: true)
    }

    /// Abre quando o mouse para ~0,2s sobre o notch; fecha ao sair da área aberta.
    private func trackMouse() {
        guard panel.isVisible else { return }
        let f = screen.frame, s = model.shapeSize
        var hot = NSRect(x: f.midX - s.width / 2, y: f.maxY - s.height, width: s.width, height: s.height)
        // Fechada, só o notch em si abre a ilha: as asas cobrem itens da barra,
        // e parar o mouse num deles para clicar não pode abrir o painel. A
        // faixa de aviso (música, e-mail) fica embaixo da barra e também abre.
        if !model.expanded {
            let g = model.geometry
            hot = NSRect(x: f.midX - g.width / 2, y: f.maxY - s.height, width: g.width, height: s.height)
        }
        // Aberta, a área inclui a coluna de abas que flutua à esquerda, na
        // altura DELA: com uma aba curta (e-mail vazio) a coluna passa da base
        // da ilha, e os últimos botões ficavam fora da área — ir até eles
        // fechava a ilha antes do clique (bug real, 12/2026).
        if model.expanded {
            let top = model.geometry.height + NotchLayout.railTop
            let height = top + NotchLayout.railHeight(tabs: model.island.tabs.count)
            hot = hot.union(NSRect(x: hot.minX - NotchLayout.rail, y: f.maxY - height,
                                   width: NotchLayout.rail, height: height))
        }
        hot = hot.insetBy(dx: -4, dy: -4)
        let inside = hot.contains(NSEvent.mouseLocation)
        hoverTicks = inside ? hoverTicks + 1 : 0
        let want = model.expanded ? inside : hoverTicks >= 2
        guard want != model.expanded else { return }
        model.expanded = want
        panel.ignoresMouseEvents = !want
        if want { onExpand() }
    }
}

/// Precisa poder virar janela-chave para os botões e menus do painel responderem.
private final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}
